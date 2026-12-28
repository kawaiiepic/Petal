import 'package:petal/utils/media_formatting.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/models/tmdb/tmdb_episode.dart';
import 'package:petal/models/media_card_target.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:petal/widgets/overview/episode_action_menu.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// An episode's artwork with its number, title, synopsis and date underneath.
class EpisodePortraitCard extends StatelessWidget {
  final int tmdbId;
  final TmdbEpisode episode;
  final String? fallbackImage;
  const EpisodePortraitCard({
    super.key,
    required this.tmdbId,
    required this.episode,
    this.fallbackImage,
  });

  static const width = 256.0;
  static const artworkHeight = 144.0;

  static double captionHeight(BuildContext context) =>
      18 + MediaQuery.textScalerOf(context).scale(106);

  static const _grey = ColorFilter.matrix(<double>[
    .2126, .7152, .0722, 0, 0,
    .2126, .7152, .0722, 0, 0,
    .2126, .7152, .0722, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final label = 'S${episode.seasonNumber} · E${episode.episodeNumber}';
    final image =
        episode.stillUrl ??
        (fallbackImage == null
            ? null
            : 'https://image.tmdb.org/t/p/w342$fallbackImage');
    final future = episode.isUpcoming;
    void open() => context.push(
      '/episode?tmdb=$tmdbId&s=${episode.seasonNumber}&e=${episode.episodeNumber}',
    );
    return EpisodeActionMenu(
      upcoming: future,
      tmdbId: tmdbId,
      season: episode.seasonNumber,
      episode: episode.episodeNumber,
      builder: (context, watched, busy, play) {
        final card = MediaCard(
          orientation: Orientation.landscape,
          imageUrl: image,
          label: episode.name,
          semanticLabel: '$label · ${episode.name} · ${episode.releaseLabel}',
          showLogo: false,
          showPlatform: false,
          topRightAccessory: watched
              ? Semantics(
                  label: 'Watched',
                  child: const Icon(
                    LucideIcons.check,
                    color: Colors.white,
                    size: 20,
                  ),
                )
              : null,
          showDefaultContextMenu: false,
          target: MediaCardTarget(
            tmdbId: tmdbId,
            type: MediaType.show,
            season: episode.seasonNumber,
            episode: episode.episodeNumber,
          ),
          onTap: open,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: artworkHeight,
              child: future
                  ? Opacity(
                      opacity: .55,
                      child: ColorFiltered(colorFilter: _grey, child: card),
                    )
                  : card,
            ),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: open,
                child: _caption(context, future),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _caption(BuildContext context, bool future) {
    final muted = Theme.of(context).colorScheme.mutedForeground;
    final small = TextStyle(fontSize: 12, height: 1.3, color: muted);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'EPISODE ${episode.episodeNumber}',
            maxLines: 1,
            style: small.copyWith(fontSize: 11, fontWeight: FontWeight.w600),
          ),
          Text(
            episode.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (episode.overview.trim().isNotEmpty)
            Flexible(
              child: Text(
                episode.overview.trim(),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: small,
              ),
            ),
          Text(
            [
              if (future && episode.airDate != null)
                'Coming ${episode.releaseLabel}'
              else
                episode.releaseLabel,
              if (episode.runtime > 0)
                MediaFormatting.formatRuntime(episode.runtime),
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: small,
          ),
        ],
      ),
    );
  }
}
