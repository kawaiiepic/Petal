import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/models/watch_session.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class CurrentlyWatching extends StatelessWidget {
  const CurrentlyWatching({super.key, required this.profileId});
  final String profileId;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: BackendCache.sessions,
    builder: (context, sessions, _) {
      for (final session in sessions) {
        if (session.profileId == profileId) {
          return _WatchingCard(
            key: ValueKey((session.tmdbId, session.season, session.episode)),
            session: session,
          );
        }
      }
      return const SizedBox.shrink();
    },
  );
}

class _WatchingCard extends StatefulWidget {
  const _WatchingCard({super.key, required this.session});
  final WatchSession session;
  @override
  State<_WatchingCard> createState() => _WatchingCardState();
}

class _WatchingCardState extends State<_WatchingCard> {
  late final Future<String?> _art = _loadArt();
  Future<String?> _loadArt() async {
    final s = widget.session;
    if (s.isShow) {
      if (s.season != null && s.episode != null) {
        try {
          final ep = await TMDB.tvEpisode(s.tmdbId, s.season!, s.episode!);
          if (ep.stillPath?.isNotEmpty == true) return ep.stillPath;
        } catch (_) {}
      }
      return (await TMDB.tvShow(s.tmdbId)).backdropPath;
    }
    return (await TMDB.movie(s.tmdbId)).backdropPath;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final colors = Theme.of(context).colorScheme;
    final episodeLabel = [
      if (s.season != null) 'S${s.season}',
      if (s.episode != null) 'E${s.episode}',
      if (s.episodeTitle?.trim().isNotEmpty == true) s.episodeTitle!,
    ].join(' · ');
    final progress = s.progress.clamp(0.0, 1.0).toDouble();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          const Text(
            'Currently watching',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => context.push(
              s.isShow && s.season != null && s.episode != null
                  ? '/episode?tmdb=${s.tmdbId}&s=${s.season}&e=${s.episode}'
                  : '/${s.isShow ? 'series' : 'movie'}?tmdb=${s.tmdbId}',
            ),
            child: PetalCard(
              child: Row(
                spacing: 12,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 116,
                      height: 76,
                      child: FutureBuilder<String?>(
                        future: _art,
                        builder: (context, snapshot) {
                          final path = snapshot.data;
                          if (path == null || path.isEmpty)
                            return const Center(child: Icon(LucideIcons.film));
                          return CachedNetworkImage(
                            imageUrl: Api.proxyImage(
                              path.startsWith('http')
                                  ? path
                                  : 'https://image.tmdb.org/t/p/w500$path',
                            ),
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) =>
                                const Icon(LucideIcons.film),
                          );
                        },
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 5,
                      children: [
                        Row(
                          spacing: 5,
                          children: [
                            Icon(
                              s.playing ? LucideIcons.play : LucideIcons.pause,
                              size: 13,
                              color: colors.primary,
                            ),
                            Flexible(
                              child: Text(
                                s.playing ? 'Playing' : 'Paused',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colors.mutedForeground,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          s.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        if (s.isShow && episodeLabel.isNotEmpty)
                          Text(
                            episodeLabel,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: SizedBox(
                            height: 4,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ColoredBox(color: colors.muted),
                                FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: progress,
                                  child: ColoredBox(color: colors.primary),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Text(
                          '${(progress * 100).round()}% watched',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
