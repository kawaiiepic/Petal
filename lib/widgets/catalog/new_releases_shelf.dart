import 'package:go_router/go_router.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/widgets/home_section.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:petal/widgets/media/poster_card_shelf.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class NewReleasesShelf extends StatefulWidget {
  const NewReleasesShelf({super.key});
  @override
  State<NewReleasesShelf> createState() => _NewReleasesShelfState();
}

class _NewReleasesShelfState extends State<NewReleasesShelf> {
  late Future<List<(String, Map)>> _titles = _load();

  Future<List<(String, Map)>> _load() async {
    final now = DateTime.now();
    String date(DateTime day) => day.toIso8601String().split('T').first;
    final results = await Future.wait(['movie', 'tv'].map((type) async {
      final field = type == 'movie' ? 'primary_release_date' : 'first_air_date';
      final uri = Uri(path: '/discover/$type', queryParameters: {
        '$field.gte': date(now.subtract(const Duration(days: 30))),
        '$field.lte': date(now),
        'sort_by': 'popularity.desc',
        'include_adult': 'false',
      });
      final response = await TMDB.tmdbApi(uri.toString());
      return [for (final row in (response.data['results'] as List).whereType<Map>())
        if (row['id'] is int) (type, row)];
    }));
    final titles = results.expand((group) => group).toList();
    String released((String, Map) item) =>
        item.$2[item.$1 == 'movie' ? 'release_date' : 'first_air_date'] as String? ?? '';
    titles.sort((a, b) => released(b).compareTo(released(a)));
    return titles;
  }

  @override
  Widget build(BuildContext context) => HomeSection(title: 'New releases',
    child: FutureBuilder<List<(String, Map)>>(future: _titles, builder: (context, snapshot) {
      if (snapshot.hasError) return PetalButton.outline(
          onPressed: () => setState(() => _titles = _load()), child: const Text('Retry new releases'));
      final titles = snapshot.data;
      if (titles != null && titles.isEmpty) return const Text('No recent releases.');
      return PosterCardShelf(itemCount: titles?.length ?? 6, itemBuilder: (_, i) {
        if (titles == null) return const MediaCard(isLoading: true);
        final (type, row) = titles[i];
        final poster = row['poster_path'];
        return MediaCard(label: (row['title'] ?? row['name']) as String?,
            imageUrl: poster == null ? null : 'https://image.tmdb.org/t/p/w342$poster',
            onTap: () => context.push('/${type == 'movie' ? 'movie' : 'series'}?tmdb=${row['id']}'));
      });
    }),
  );
}
