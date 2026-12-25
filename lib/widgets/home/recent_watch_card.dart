import 'package:go_router/go_router.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/collection_metadata.dart';
import 'package:petal/models/media_card_target.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/tmdb_episode.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/models/watch_history/recent_watch.dart';
import 'package:petal/utils/watch_meta.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:petal/widgets/media/title_metadata_builder.dart';
import 'package:petal/widgets/watch_meta_overlay.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class RecentWatchCard extends StatefulWidget {
  final RecentWatch item;
  const RecentWatchCard({super.key, required this.item});

  @override
  State<RecentWatchCard> createState() => _RecentWatchCardState();
}

class _RecentWatchCardState extends State<RecentWatchCard> {
  RecentWatch get item => widget.item;
  bool get hasEpisode =>
      item.type == MediaType.show &&
      item.season != null &&
      item.episode != null;
  Future<TmdbEpisode>? _episode;

  @override
  void didUpdateWidget(RecentWatchCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.item;
    if (old.tmdbId != item.tmdbId ||
        old.type != item.type ||
        old.season != item.season ||
        old.episode != item.episode) {
      _episode = null;
    }
  }

  @override
  Widget build(BuildContext context) => TitleMetadataBuilder(
    tmdbId: item.tmdbId,
    type: item.type,
    builder: (context, title) {
      if (!hasEpisode) return _card(title, null);
      // The backdrop can be displayed before the episode still is available.
      return FutureBuilder<TmdbEpisode>(
        key: ValueKey((item.tmdbId, item.season, item.episode)),
        initialData: CollectionMetadata.peekEpisode(
          item.tmdbId,
          item.season!,
          item.episode!,
        ),
        future: _episode ??= CollectionMetadata.episode(
          item.tmdbId,
          item.season!,
          item.episode!,
        ),
        builder: (_, episode) => _card(title, episode.data),
      );
    },
  );

  Widget _card(AsyncSnapshot<Object> snapshot, TmdbEpisode? episode) {
    final data = snapshot.data;
    final show = data is TmdbShow ? data : null;
    final movie = data is TmdbMovie ? data : null;
    final path = [
      episode?.stillPath,
      show?.backdropPath,
      movie?.backdropPath,
      show?.posterPath,
      movie?.posterPath,
    ].whereType<String>().where((p) => p.isNotEmpty).firstOrNull;
    return MediaCard(
      showTitleOnArtworkError: true,
      isLoading:
          !snapshot.hasData &&
          path == null &&
          snapshot.connectionState != ConnectionState.done,
      orientation: Orientation.landscape,
      onTap: () => context.push(
        item.type == MediaType.show
            ? '/series?tmdb=${item.tmdbId}'
            : '/movie?tmdb=${item.tmdbId}',
      ),
      imageUrl: path == null
          ? null
          : Api.proxyImage(
              path.startsWith('http')
                  ? path
                  : 'https://image.tmdb.org/t/p/w780$path',
            ),
      label: show?.name ?? movie?.title ?? episode?.name,
      overlay: Positioned(
        left: 8,
        right: 8,
        bottom: 8,
        child: WatchMetaOverlay(
          durationLabel: hasEpisode
              ? 'S${item.season} · E${item.episode}'
              : null,
          remainingLabel: WatchMeta.relative(item.at),
        ),
      ),
      target: MediaCardTarget(
        tmdbId: item.tmdbId,
        type: item.type,
        totalEpisodes: show?.numberOfEpisodes,
        season: item.season,
        episode: item.episode,
      ),
    );
  }
}
