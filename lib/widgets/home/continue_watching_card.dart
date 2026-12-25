import 'package:go_router/go_router.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/collection_metadata.dart';
import 'package:petal/models/media_card_target.dart';
import 'package:petal/models/tmdb/tmdb_episode.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/models/watch_history/continue_watching_item.dart';
import 'package:petal/models/watch_history/movie_item.dart';
import 'package:petal/models/watch_history/show_item.dart';
import 'package:petal/utils/watch_meta.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:petal/widgets/watch_meta_overlay.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

class ContinueWatchingCard extends StatefulWidget {
  final ContinueWatchingItem state;
  final bool openOverview;

  const ContinueWatchingCard({
    super.key,
    required this.state,
    this.openOverview = false,
  });

  @override
  State<StatefulWidget> createState() => _ContinueWatchingCardState();
}

class _ContinueWatchingCardState extends State<ContinueWatchingCard>
    with AutomaticKeepAliveClientMixin<ContinueWatchingCard> {
  Future<TmdbEpisode>? _futureEpisode;
  Future<TmdbShow>? _futureShow;
  Future<TmdbMovie>? _futureMovie;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadFutures(widget.state);
  }

  @override
  void didUpdateWidget(covariant ContinueWatchingCard oldWidget) {
    super.didUpdateWidget(oldWidget);

    final oldState = oldWidget.state;
    final newState = widget.state;

    if (oldState.tmdbId != newState.tmdbId ||
        oldState.runtimeType != newState.runtimeType) {
      _loadFutures(newState);
      return;
    }

    if (oldState is ShowItem && newState is ShowItem) {
      final oldNext = oldState.nextEpisode;
      final newNext = newState.nextEpisode;
      final episodeChanged =
          oldNext?.season != newNext?.season ||
          oldNext?.episode != newNext?.episode;
      if (episodeChanged) {
        _futureEpisode = newNext == null
            ? null
            : CollectionMetadata.episode(newState.tmdbId, newNext.season, newNext.episode);
      }
    }
  }

  void _loadFutures(ContinueWatchingItem state) {
    if (state is ShowItem) {
      _futureShow = CollectionMetadata.get(state.tmdbId, state.mediaType).then((data) => data as TmdbShow);
      final next = state.nextEpisode;
      _futureEpisode = next == null
          ? null
          : CollectionMetadata.episode(state.tmdbId, next.season, next.episode);
    } else {
      _futureMovie = CollectionMetadata.get(state.tmdbId, state.mediaType).then((data) => data as TmdbMovie);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final state = widget.state;
    if (state is ShowItem) return episodeWidget(state);
    if (state is MovieItem) return movieWidget(state);
    return const SizedBox.shrink();
  }

  Widget episodeWidget(ShowItem state) {
    final next = state.nextEpisode;
    return FutureBuilder<TmdbEpisode>(
      key: ValueKey((state.tmdbId, next?.season, next?.episode)),
      initialData: next == null ? null : CollectionMetadata.peekEpisode(state.tmdbId, next.season, next.episode),
      future: _futureEpisode,
      builder: (context, snapshot) => MediaCard(
        showTitleOnArtworkError: true,
        isLoading: !snapshot.hasData && snapshot.connectionState == ConnectionState.waiting,
        orientation: Orientation.landscape,
        primaryActionLabel: widget.openOverview ? 'View episode' : 'Resume',
        showProgress: false,
        target: MediaCardTarget(
          tmdbId: state.tmdbId,
          type: state.mediaType,
          season: state.nextEpisode?.season,
          episode: state.nextEpisode?.episode,
        ),
        extraContextItems: [
          if (widget.openOverview && next != null)
            MenuButton(
              leading: const Icon(LucideIcons.play),
              child: const Text('Resume'),
              onPressed: (_) => context.push(
                '/player?media=${state.tmdbId}&s=${next.season}&e=${next.episode}&p=${next.completion}',
              ),
            ),
          MenuButton(
            leading: const Icon(LucideIcons.repeat2),
            child: const Text('Restart'),
            onPressed: (_) => context.push(
              '/player?media=${state.tmdbId}${state.nextEpisode != null ? '&s=${state.nextEpisode!.season}&e=${state.nextEpisode!.episode}' : ''}&p=0',
            ),
          ),
        ],
        onTap: () {
          if (next == null) return;
          context.push(
            widget.openOverview
                ? '/episode?tmdb=${state.tmdbId}&s=${next.season}&e=${next.episode}'
                : '/player?media=${state.tmdbId}&s=${next.season}&e=${next.episode}${next.completion > 0.0 && next.completion < 1.0 ? '&p=${next.completion}' : ''}',
          );
        },
        imageUrl: snapshot.data?.stillUrl,
        label: snapshot.data?.name,
        overlay: Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: FutureBuilder<TmdbShow>(
            initialData: CollectionMetadata.peek(state.tmdbId, state.mediaType) as TmdbShow?,
            future: _futureShow,
            builder: (context, showSnap) {
              final episode = snapshot.data;
              final show = showSnap.data;
              final runtime = WatchMeta.episodeMinutes(
                show,
                episodeRuntime: episode?.runtime,
              );
              final aired = show == null ? 0 : WatchMeta.airedEpisodes(show);
              final watched = WatchMeta.watchedEpisodesFromShow(state);
              final left = aired > 0 ? (aired - watched).clamp(0, aired) : 0;
              return WatchMetaOverlay(
                playback: true,
                progress: next?.completion,
                episodeLabel: next == null
                    ? null
                    : 'S${next.season} · E${next.episode}',
                durationLabel: WatchMeta.minutes(runtime),
                remainingLabel: WatchMeta.remainingLabel(
                  left: left,
                  minutesEach: runtime,
                  currentCompletion: next?.completion ?? 0,
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  String? _movieArtwork(TmdbMovie? movie) {
    final path = movie?.backdropPath ?? movie?.posterPath;
    if (path == null || path.isEmpty) return null;
    return Api.proxyImage(path.startsWith('http') ? path : 'https://image.tmdb.org/t/p/w780$path');
  }

  Widget movieWidget(MovieItem state) => FutureBuilder<TmdbMovie>(
    key: ValueKey(state.tmdbId),
    initialData: CollectionMetadata.peek(state.tmdbId, state.mediaType) as TmdbMovie?,
    future: _futureMovie,
    builder: (context, snapshot) => MediaCard(
      showTitleOnArtworkError: true,
      isLoading: !snapshot.hasData && snapshot.connectionState != ConnectionState.done,
      orientation: Orientation.landscape,
      primaryActionLabel: widget.openOverview ? 'View movie' : 'Resume',
      showProgress: false,
      target: MediaCardTarget(tmdbId: state.tmdbId, type: state.mediaType),
      extraContextItems: [
        if (widget.openOverview)
          MenuButton(
            leading: const Icon(LucideIcons.play),
            child: const Text('Resume'),
            onPressed: (_) => context.push(
              '/player?media=${state.tmdbId}&p=${state.completion}',
            ),
          ),
        MenuButton(
          leading: const Icon(LucideIcons.repeat2),
          child: const Text('Restart'),
          onPressed: (_) => context.push('/player?media=${state.tmdbId}&p=0'),
        ),
      ],
      onTap: () {
        context.push(
          widget.openOverview
              ? '/movie?tmdb=${state.tmdbId}'
              : '/player?media=${state.tmdbId}${state.completion > 0.0 && state.completion < 1.0 ? '&p=${state.completion}' : ''}',
        );
      },
      imageUrl: _movieArtwork(snapshot.data),
      label: snapshot.data?.title,
      overlay: Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: WatchMetaOverlay(
          playback: true,
          progress: state.completion,
          episodeLabel: 'Movie',
          durationLabel: WatchMeta.minutes(snapshot.data?.runtime ?? 0),
          remainingLabel: () {
            final runtime = snapshot.data?.runtime ?? 0;
            if (runtime <= 0 || state.completion <= 0 || state.completion >= 1)
              return null;
            final left = ((1 - state.completion) * runtime).round();
            final label = WatchMeta.minutes(left);
            return label.isEmpty ? null : '$label left';
          }(),
        ),
      ),
    ),
  );
}
