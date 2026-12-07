import 'package:go_router/go_router.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class ProviderCategories extends StatefulWidget {
  const ProviderCategories({super.key});

  @override
  State<ProviderCategories> createState() => _ProviderCategoriesState();
}

class _ProviderCategoriesState extends State<ProviderCategories> {
  String? _region;
  late Future<List<Map>> _providers;

  Future<List<Map>> _load(String region) async {
    final response = await TMDB.tmdbApi('/watch/providers/movie?watch_region=$region');
    return (response.data['results'] as List).whereType<Map>().toList();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final region = Localizations.maybeLocaleOf(context)?.countryCode ??
        View.of(context).platformDispatcher.locale.countryCode ?? 'US';
    if (region != _region) {
      _region = region;
      _providers = _load(region);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map>>(
    future: _providers,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return PetalButton.outline(onPressed: () => setState(() => _providers = _load(_region!)),
            child: const Text('Retry streaming providers'));
      }
      final providers = snapshot.data;
      if (providers == null || providers.isEmpty) return const SizedBox.shrink();
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Streaming providers', style: TextStyle(fontWeight: FontWeight.w700)),
        SizedBox(height: 52, child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: providers.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final row = providers[index];
            final name = row['provider_name'] as String;
            return Center(child: PetalButton.outline(
              child: Text(name),
              onPressed: () => context.push(Uri(path: '/petal-catalog', queryParameters: {
                'provider': row['provider_id'].toString(), 'name': name,
              }).toString()),
            ));
          },
        )),
      ]);
    },
  );
}
