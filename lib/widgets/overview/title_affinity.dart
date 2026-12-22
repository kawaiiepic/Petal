import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/utils/taste_match.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Reuse the app's metadata queue and cache. Only title metadata is shared
/// between profiles. A change of profile or feedback resets the result.
class TitleAffinity extends StatelessWidget {
  const TitleAffinity({super.key, required this.target});
  final TasteTitle target;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      BackendApi.authState,
      UserLibrary.ratings,
      BackendCache.watchHistory,
    ]),
    builder: (context, _) {
      final scope = BackendApi.profileCacheKey;
      if (scope == null) return const SizedBox.shrink();
      final seeds = TasteMatch.seeds(target.key, [
        for (final item in UserLibrary.ratedTitles())
          (key: (item.type, item.tmdbId), rating: item.rating),
      ], BackendCache.watchHistory.value);
      if (seeds.isEmpty) return const SizedBox.shrink();
      return _TasteLine(
        key: ValueKey((scope, target.key, seeds.join('|'))),
        target: target,
        seeds: seeds,
      );
    },
  );
}

class _TasteLine extends StatefulWidget {
  const _TasteLine({super.key, required this.target, required this.seeds});
  final TasteTitle target;
  final List<TasteSeed> seeds;

  @override
  State<_TasteLine> createState() => _TasteLineState();
}

class _TasteLineState extends State<_TasteLine> {
  late final _examples = _load();

  Future<TasteTitle?> _lookup(TasteKey key) async {
    final (type, id) = key;
    final movie = type == MediaType.movie;
    try {
      final response = await TMDB
          .tmdbApi('/${movie ? 'movie' : 'tv'}/$id?append_to_response=credits')
          .timeout(const Duration(seconds: 4));
      final data = response.data;
      if (data is! Map<String, dynamic> || data['id'] != id) return null;
      return movie
          ? TasteTitle.movie(TmdbMovie.fromJson(data))
          : TasteTitle.show(TmdbShow.fromJson(data));
    } catch (_) {
      // Missing metadata for one favorite shouldn't discard the rest.
      return null;
    }
  }

  Future<List<TasteTitle?>> _load() async {
    final seeds = widget.seeds;
    final examples = <TasteTitle?>[];
    // Keep a metadata slot available for playback and foreground navigation.
    for (var i = 0; i < seeds.length && mounted; i += 2) {
      examples.addAll(
        await Future.wait(seeds.skip(i).take(2).map((s) => _lookup(s.key))),
      );
    }
    return examples;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _examples,
    builder: (context, snapshot) {
      final examples = snapshot.data;
      if (examples == null) return const SizedBox.shrink();
      final result = TasteMatch.compare(widget.target, [
        for (final (i, title) in examples.indexed)
          if (title != null) (title, widget.seeds[i].rating),
      ]);
      if (result == null) return const SizedBox.shrink();
      final colors = Theme.of(context).colorScheme;
      final accent = colors.brightness == Brightness.dark
          ? const Color(0xff7edbb2)
          : const Color(0xff076343);
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 5,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Icon(LucideIcons.heart, size: 15, color: accent),
                Flexible(
                  child: Text(
                    '${result.percent}% taste match',
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              result.explanation,
              style: TextStyle(
                fontSize: 14,
                height: 1.35,
                color: colors.mutedForeground,
              ),
            ),
          ],
        ),
      );
    },
  );
}
