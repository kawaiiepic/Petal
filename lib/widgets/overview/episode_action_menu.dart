import 'package:petal/api/tmdb/tmdb.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:petal/utils/show_playback.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/api/history_actions.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/utils/app_notifications.dart';
import 'package:petal/utils/watch_progress.dart';
import 'package:petal/widgets/ios/ios_context_menu.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Shared episode actions for overview playback and season episode rows.
class EpisodeActionMenu extends StatefulWidget {
  final int tmdbId, season, episode;
  final bool upcoming;
  final Widget Function(BuildContext, bool, bool, VoidCallback) builder;
  const EpisodeActionMenu({super.key, this.upcoming = false, required this.tmdbId,
    required this.season, required this.episode, required this.builder});

  @override
  State<EpisodeActionMenu> createState() => _EpisodeActionMenuState();
}

class _EpisodeActionMenuState extends State<EpisodeActionMenu> {
  bool _busy = false;

  double get _completion =>
      UserLibrary.pendingCompletion(widget.tmdbId, MediaType.show) ??
      WatchProgress.playbackCompletion(
        tmdbId: widget.tmdbId, type: MediaType.show,
        season: widget.season, episode: widget.episode,
        history: BackendCache.watchHistory.value,
        nextUp: BackendCache.continueWatching.value,
      ) ?? 0;

  Future<void> _run({bool play = false, bool rewatch = false, bool through = false,
      double? completion}) async {
    final profile = BackendApi.profileCacheKey;
    if (_busy || profile == null) return;
    final id = widget.tmdbId, season = widget.season, episode = widget.episode;
    final resume = _completion;
    setState(() => _busy = true);
    try {
      if (through) {
        final confirmed = await ios.showCupertinoDialog<bool>(context: context, builder: (ctx) => ios.CupertinoAlertDialog(
          title: Text('Mark watched through S$season E$episode?'),
          content: const Text('Includes earlier aired episodes, excluding specials. This bulk edit cannot be undone.'),
          actions: [ios.CupertinoDialogAction(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ios.CupertinoDialogAction(onPressed: () => Navigator.pop(ctx, true), child: const Text('Mark watched'))],
        ));
        if (!mounted || confirmed != true || profile != BackendApi.profileCacheKey) return;
        await HistoryActions.markThrough(id, (season: season, episode: episode));
        if (mounted && profile == BackendApi.profileCacheKey) showToast(context: context, builder: (_, _) => Text('Watched through S$season E$episode'));
      } else if (rewatch) {
        await HistoryActions.rewatch(id, MediaType.show,
          season: season, episode: episode);
      } else if (completion != null) {
        await HistoryActions.setProgress(id, MediaType.show, completion,
          season: season, episode: episode);
      }
      if (!mounted || profile != BackendApi.profileCacheKey ||
          id != widget.tmdbId || season != widget.season ||
          episode != widget.episode) return;
      if (play) {
        await context.push('/player?media=$id&s=$season&e=$episode&p=${rewatch ? 0 : WatchProgress.isPartial(resume) ? resume : 0}');
      }
    } catch (error) {
      if (mounted) AppNotifications.sendNotification(
        const Text('Could not update episode'),
        Text(HistoryActions.errorMessage(error)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startShowRewatch() async {
    final profile = BackendApi.profileCacheKey;
    final id = widget.tmdbId;
    if (_busy || profile == null) return;
    setState(() => _busy = true);
    try {
      final show = await TMDB.tvShow(id);
      final target = await ShowPlayback.resolve(
        show: show, history: const [], nextUp: const [],
        loadSeason: (season) => TMDB.tvSeason(id, season),
      );
      final first = target.episode;
      if (first == null) throw StateError('No aired episodes are available.');
      if (!mounted || profile != BackendApi.profileCacheKey ||
          widget.tmdbId != id) return;
      await HistoryActions.startTitleRewatch(id, MediaType.show);
      if (!mounted || profile != BackendApi.profileCacheKey ||
          widget.tmdbId != id) return;
      await context.push('/player?media=$id&s=${first.seasonNumber}&e=${first.episodeNumber}&p=0');
    } catch (error) {
      if (mounted) AppNotifications.sendNotification(
        const Text('Could not start show rewatch'),
        Text(HistoryActions.errorMessage(error)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      BackendCache.watchHistory, BackendCache.continueWatching,
      UserLibrary.pendingWatched,
    ]),
    builder: (context, _) {
      final watched = WatchProgress.isWatched(_completion);
      final disabled = _busy || BackendApi.profileCacheKey == null ||
          UserLibrary.isChangingWatched(widget.tmdbId, MediaType.show);
      void play() => _run(play: true, rewatch: watched);
      if (widget.upcoming) return widget.builder(context, watched, true, () {});
      return PetalContextMenu(
        items: [
          MenuButton(
            leading: const Icon(LucideIcons.play),
            onPressed: disabled ? null : (_) => play(),
            child: Text(watched ? 'Rewatch' : 'Play'),
          ),
          MenuButton(
            leading: const Icon(LucideIcons.rotateCcw),
            onPressed: disabled ? null : (_) => _startShowRewatch(),
            child: const Text('Start rewatch'),
          ),
          MenuButton(
            leading: const Icon(LucideIcons.check),
            onPressed: disabled ? null :
                (_) => _run(completion: watched ? 0 : 1),
            child: Text(_busy ? 'Saving…' :
                watched ? 'Mark as unwatched' : 'Mark as watched'),
          ),
          if (widget.season > 0 && (widget.season > 1 || widget.episode > 1)) MenuButton(
            onPressed: disabled ? null : (_) => _run(through: true),
            child: const Text('Mark watched through this episode'),
          ),
          MenuButton(
            leading: const Icon(LucideIcons.server),
            onPressed: (_) => context.push(
              '/streams?show=${widget.tmdbId}&s=${widget.season}&e=${widget.episode}'),
            child: const Text('Select source'),
          ),
          MenuButton(
            leading: const Icon(LucideIcons.download),
            onPressed: (_) => context.push(
              '/streams?show=${widget.tmdbId}&s=${widget.season}&e=${widget.episode}&download=1'),
            child: const Text('Download'),
          ),
        ],
        child: widget.builder(context, watched, disabled, play),
      );
    },
  );
}
