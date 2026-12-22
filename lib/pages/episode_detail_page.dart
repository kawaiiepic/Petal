import 'package:petal/api/user_library.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/widgets/overview/episode_action_menu.dart';
import 'package:petal/api/history_actions.dart';
import 'package:petal/widgets/media/media_progress_bar.dart';
import 'package:petal/models/media_card_target.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/utils/watch_progress.dart';
import 'package:petal/utils/app_notifications.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:petal/widgets/overview/overview_hero.dart';
import 'package:petal/widgets/connection_error_view.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/models/tmdb/tmdb_episode.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/widgets/ios/ios_context_menu.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shadcn_flutter_skeletonizer/shadcn_flutter_skeletonizer.dart';

class EpisodeDetailPage extends StatefulWidget {
  final int tmdbId;
  final int season;
  final int episode;
  final bool popup;
  final ScrollController? scrollController;

  const EpisodeDetailPage({
    super.key,
    required this.tmdbId,
    required this.season,
    required this.episode,
    this.popup = false,
    this.scrollController,
  });

  @override
  State<EpisodeDetailPage> createState() => _EpisodeDetailPageState();
}

class _EpisodeDetailPageState extends State<EpisodeDetailPage> {
  Future<List<dynamic>> _load() => Future.wait([
    TMDB.tvShow(widget.tmdbId),
    TMDB.tvEpisode(widget.tmdbId, widget.season, widget.episode),
  ]);

  late Future<List<dynamic>> _future = _load();

  @override
  void initState() {
    super.initState();
    BackendCache.fetchWatchHistory();
  }

  bool get _watched =>
      UserLibrary.pendingCompletion(widget.tmdbId, MediaType.show) != null
      ? UserLibrary.pendingCompletion(widget.tmdbId, MediaType.show)! >= 1
      : BackendCache.watchHistory.value
            .where(
              (item) =>
                  item.tmdbId == widget.tmdbId &&
                  item.mediaType == MediaType.show,
            )
            .expand((item) => item.episodes)
            .any(
              (episode) =>
                  episode.season == widget.season &&
                  episode.episode == widget.episode &&
                  WatchProgress.isWatched(episode.completion),
            );

  Future<void> _toggleWatched() async {
    final profile = BackendApi.profileCacheKey;
    if (profile == null) return;
    try {
      await BackendCache.fetchWatchHistory();
      if (profile != BackendApi.profileCacheKey) return;
      await HistoryActions.setProgress(
        widget.tmdbId,
        MediaType.show,
        _watched ? 0 : 1,
        season: widget.season,
        episode: widget.episode,
      );
      await Future.wait([
        BackendCache.fetchWatchHistory(force: true),
        BackendCache.fetchContinueWatching(),
      ]);
    } catch (_) {
      if (mounted)
        AppNotifications.sendNotification(
          const Text('Could not update episode'),
          const Text('Please try again.'),
        );
    }
  }

  void _openSourcePicker({bool download = false}) {
    final router = GoRouter.of(context);
    final route =
        '/streams?show=${widget.tmdbId}&s=${widget.season}&e=${widget.episode}'
        '${download ? '&download=1' : ''}';
    // Both routes are root-level sheets; closing the picker reveals this episode.
    router.push(route);
  }

  void _openShowPage() {
    final router = GoRouter.of(context);
    final route = '/series?tmdb=${widget.tmdbId}';
    // A root-navigator sheet must be removed before pushing a shell route.
    // Pushing directly from it can create a second copy of the navigation shell.
    if (widget.popup && router.canPop()) {
      router.pop();
    }
    final current = router.state.uri;
    if (current.path == '/series' &&
        current.queryParameters['tmdb'] == widget.tmdbId.toString()) {
      return;
    }
    const shellPaths = {
      '/',
      '/collection',
      '/history',
      '/downloads',
      '/search',
      '/series',
      '/movie',
    };
    if (shellPaths.contains(current.path)) {
      router.push(route);
    } else {
      // A standalone episode deep link has no browsing shell underneath.
      router.go(route);
    }
  }

  String _date(DateTime? date) {
    if (date == null) return '';
    return '${date.month}/${date.day}/${date.year}';
  }

  String _runtime(int minutes) {
    if (minutes <= 0) return '';
    if (minutes < 60) return '${minutes}m';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return rest == 0 ? '${hours}h' : '${hours}h ${rest}m';
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return ConnectionErrorView(
            error: snapshot.error,
            onRetry: () => setState(() => _future = _load()),
          );
        final loading = snapshot.connectionState != ConnectionState.done;
        final show = snapshot.hasData ? snapshot.data![0] as TmdbShow : null;
        final episode = snapshot.hasData
            ? snapshot.data![1] as TmdbEpisode
            : null;
        final upcoming = episode?.isUpcoming ?? false;
        final still = episode?.stillPath;
        final backdrop = show?.backdropPath;
        final imagePath = (still != null && still.isNotEmpty)
            ? still
            : backdrop;
        final guest = episode?.guestStars.take(12).toList() ?? const [];

        return ListenableBuilder(
          listenable: Listenable.merge([
            BackendCache.watchHistory,
            UserLibrary.pendingWatched,
          ]),
          builder: (context, _) => PetalContextMenu(
            items: upcoming || loading
                ? const []
                : [
                    MenuButton(
                      leading: const Icon(LucideIcons.check),
                      child: Text(
                        UserLibrary.isChangingWatched(
                              widget.tmdbId,
                              MediaType.show,
                            )
                            ? 'Saving show watch status…'
                            : _watched
                            ? 'Mark as Unwatched'
                            : 'Mark as Watched',
                      ),
                      onPressed:
                          UserLibrary.isChangingWatched(
                            widget.tmdbId,
                            MediaType.show,
                          )
                          ? null
                          : (_) => _toggleWatched(),
                    ),
                  ],
            child: Container(
              color: Theme.of(context).colorScheme.background,
              child: CustomScrollView(
                controller: widget.scrollController,
                primary: false,
                shrinkWrap: widget.popup,
                physics: const ClampingScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: OverviewBackdrop(
                            url: imagePath == null || imagePath.isEmpty
                                ? null
                                : imagePath.startsWith('http')
                                ? imagePath
                                : 'https://image.tmdb.org/t/p/w1280$imagePath',
                          ),
                        ),
                        Container(
                          width: double.infinity,
                          alignment: Alignment.bottomLeft,
                          constraints: BoxConstraints(
                            minHeight: imagePath?.isNotEmpty == true
                                ? 270
                                : 160,
                          ),
                          padding: EdgeInsets.fromLTRB(
                            16,
                            widget.popup
                                ? 18
                                : MediaQuery.paddingOf(context).top + 16,
                            16,
                            20,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (show != null)
                                PetalButton.ghost(
                                  onPressed: _openShowPage,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          show.name,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                      const Icon(
                                        LucideIcons.chevronRight,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                    ],
                                  ),
                                ),
                              Text(
                                episode?.name.isNotEmpty == true
                                    ? episode!.name
                                    : 'Episode ${widget.episode}',
                                style: const TextStyle(
                                  fontSize: 28,
                                  height: 1.14,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                [
                                      'S${widget.season} · E${widget.episode}',
                                      if (episode != null)
                                        _runtime(episode.runtime),
                                      if (episode?.airDate != null && !upcoming)
                                        _date(episode!.airDate),
                                    ]
                                    .where((part) => part.isNotEmpty)
                                    .join('  ·  '),
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFFE6E3EA),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (snapshot.hasData)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: MediaProgressBar(
                              target: MediaCardTarget(
                                tmdbId: widget.tmdbId,
                                type: MediaType.show,
                                season: widget.season,
                                episode: widget.episode,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        TvLayout.isCompact(context) ? 12 : 24,
                        16,
                        TvLayout.isCompact(context) ? 12 : 24,
                        TvLayout.isCompact(context) ? 24 : 32,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 16,
                        children: [
                          if (upcoming)
                            Row(
                              spacing: 10,
                              children: [
                                Icon(
                                  LucideIcons.calendar,
                                  size: 20,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                Expanded(
                                  child: Text(
                                    'Airs ${episode!.releaseLabel}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                EpisodeActionMenu(
                                  tmdbId: widget.tmdbId,
                                  season: widget.season,
                                  episode: widget.episode,
                                  builder: (context, watched, busy, play) =>
                                      PetalButton.primary(
                                        onPressed: snapshot.hasData && !busy
                                            ? play
                                            : null,
                                        leading: const Icon(
                                          LucideIcons.play,
                                          size: 18,
                                        ),
                                        child: Text(
                                          busy
                                              ? 'Starting…'
                                              : watched
                                              ? 'Rewatch'
                                              : 'Play',
                                        ),
                                      ),
                                ),
                                PetalButton.secondary(
                                  onPressed: snapshot.hasData
                                      ? () => _openSourcePicker()
                                      : null,
                                  leading: const Icon(
                                    LucideIcons.server,
                                    size: 18,
                                  ),
                                  child: const Text('Source'),
                                ),
                                PetalButton.secondary(
                                  onPressed: snapshot.hasData
                                      ? () => _openSourcePicker(download: true)
                                      : null,
                                  leading: const Icon(
                                    LucideIcons.download,
                                    size: 18,
                                  ),
                                  child: const Text('Download'),
                                ),
                              ],
                            ),
                          if ((episode?.overview ?? '').isNotEmpty)
                            Text(
                              episode!.overview,
                              style: TextStyle(fontSize: 16, height: 1.4),
                            )
                          else if (!snapshot.hasData)
                            Text(
                              'Loading episode\u2026',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .mutedForeground,
                              ),
                            )
                          else
                            Text(
                              'No synopsis for this episode.',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .mutedForeground,
                              ),
                            ),
                          if (guest.isNotEmpty) ...[
                            Text(
                              'Guest stars',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(
                              height: 160,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: guest.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 12),
                                itemBuilder: (context, index) {
                                  final person = guest[index];
                                  return GestureDetector(
                                    onTap: () =>
                                        context.push('/person/${person.id}'),
                                    child: SizedBox(
                                      width: 96,
                                      child: Column(
                                        children: [
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            child: person.profilePath == null
                                                ? Container(
                                                    width: 96,
                                                    height: 96,
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .foreground
                                                        .withValues(
                                                          alpha: 0.08,
                                                        ),
                                                    child: const Icon(
                                                      LucideIcons.user,
                                                    ),
                                                  )
                                                : CachedNetworkImage(
                                                    imageUrl:
                                                        'https://image.tmdb.org/t/p/w185${person.profilePath}',
                                                    width: 96,
                                                    height: 96,
                                                    fit: BoxFit.cover,
                                                  ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            person.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            person.character,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .mutedForeground,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ).asSkeleton(enabled: loading);
      },
    );
  }
}
