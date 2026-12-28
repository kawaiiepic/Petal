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
import 'package:petal/utils/watch_progress.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:petal/widgets/watch_meta_overlay.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

class ContinueWatchingCard extends StatefulWidget {
  final ContinueWatchingItem state;

  const ContinueWatchingCard({
    super.key,
    required this.state,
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

  /// Time left in the title being watched, or its whole length before a start.
  String _timeLeft(int runtime, double completion) => WatchMeta.minutes(
    WatchProgress.isPartial(completion)
        ? ((1 - completion) * runtime).round()
        : runtime,
  );

  Widget episodeWidget(ShowItem state) => FutureBuilder<TmdbShow>(
    key: ValueKey(state.tmdbId),
    initialData: CollectionMetadata.peek(state.tmdbId, state.mediaType) as TmdbShow?,
    future: _futureShow,
    builder: (context, show) {
      final next = state.nextEpisode;
      return FutureBuilder<TmdbEpisode>(
        key: ValueKey((next?.season, next?.episode)),
        initialData: next == null ? null : CollectionMetadata.peekEpisode(state.tmdbId, next.season, next.episode),
        future: _futureEpisode,
        builder: (context, episode) => _episodeCard(state, show, episode),
      );
    },
  );

  Widget _episodeCard(ShowItem state, AsyncSnapshot<TmdbShow> showSnap,
      AsyncSnapshot<TmdbEpisode> episodeSnap) {
    final next = state.nextEpisode;
    final show = showSnap.data;
    final episode = episodeSnap.data;
    final completion = next?.completion ?? 0;
    final runtime = WatchMeta.episodeMinutes(show, episodeRuntime: episode?.runtime);
    final airDate = episode?.airDate;
    final isNew = !WatchProgress.isPartial(completion) && airDate != null &&
        DateTime.now().difference(airDate).inDays <= 7;
    final episodeRoute = next == null ? null
        : '/episode?tmdb=${state.tmdbId}&s=${next.season}&e=${next.episode}';
    return MediaCard(
      showTitleOnArtworkError: true,
      isLoading: show == null && showSnap.connectionState == ConnectionState.waiting,
      orientation: Orientation.landscape,
      primaryActionLabel: 'Play',
      showProgress: false,
      titleBottom: 36,
      titledArtwork: true,
      target: MediaCardTarget(
        tmdbId: state.tmdbId,
        type: state.mediaType,
        season: next?.season,
        episode: next?.episode,
      ),
      extraContextItems: [
        if (next != null && episodeRoute != null)
          MenuButton(
            leading: const Icon(LucideIcons.tv),
            child: const Text('Go to Episode'),
            onPressed: (_) => context.push(episodeRoute),
          ),
        MenuButton(
          leading: const Icon(LucideIcons.repeat2),
          child: const Text('Restart'),
          onPressed: (_) => context.push(
            '/player?media=${state.tmdbId}${next != null ? '&s=${next.season}&e=${next.episode}' : ''}&p=0',
          ),
        ),
      ],
      onTap: () {
        if (next == null || episodeRoute == null) return;
        context.push(
          '/player?media=${state.tmdbId}&s=${next.season}&e=${next.episode}${next.completion > 0.0 && next.completion < 1.0 ? '&p=${next.completion}' : ''}',
        );
      },
      badge: isNew ? 'New' : null,
      imageUrl: _artwork(show?.backdropPath) ?? episode?.stillUrl ?? _artwork(show?.posterPath),
      label: show?.name ?? episode?.name,
      semanticLabel: [
        show?.name,
        if (next != null) 'Season ${next.season}, episode ${next.episode}',
        episode?.name,
      ].whereType<String>().join(', '),
      overlay: Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: WatchMetaOverlay(
          playback: true,
          onKeyArt: true,
          progress: next?.completion,
          episodeLabel: next == null ? null : 'S${next.season}, E${next.episode}',
          durationLabel: _timeLeft(runtime, completion),
        ),
      ),
    );
  }

  String? _artwork(String? path) => path == null || path.isEmpty
      ? null
      : Api.proxyImage(path.startsWith('http') ? path : 'https://image.tmdb.org/t/p/w780$path');

  String? _movieArtwork(TmdbMovie? movie) =>
      _artwork(movie?.backdropPath) ?? _artwork(movie?.posterPath);

  Widget movieWidget(MovieItem state) => FutureBuilder<TmdbMovie>(
    key: ValueKey(state.tmdbId),
    initialData: CollectionMetadata.peek(state.tmdbId, state.mediaType) as TmdbMovie?,
    future: _futureMovie,
    builder: (context, snapshot) => MediaCard(
      showTitleOnArtworkError: true,
      isLoading: !snapshot.hasData && snapshot.connectionState != ConnectionState.done,
      orientation: Orientation.landscape,
      primaryActionLabel: 'Play',
      showProgress: false,
      titleBottom: 36,
      titledArtwork: true,
      target: MediaCardTarget(tmdbId: state.tmdbId, type: state.mediaType),
      extraContextItems: [
        MenuButton(
          leading: const Icon(LucideIcons.film),
          child: const Text('Go to Movie'),
          onPressed: (_) => context.push('/movie?tmdb=${state.tmdbId}'),
        ),
        MenuButton(
          leading: const Icon(LucideIcons.repeat2),
          child: const Text('Restart'),
          onPressed: (_) => context.push('/player?media=${state.tmdbId}&p=0'),
        ),
      ],
      onTap: () {
        context.push(
          '/player?media=${state.tmdbId}${state.completion > 0.0 && state.completion < 1.0 ? '&p=${state.completion}' : ''}',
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
          onKeyArt: true,
          progress: state.completion,
          durationLabel: _timeLeft(snapshot.data?.runtime ?? 0, state.completion),
        ),
      ),
    ),
  );
}
