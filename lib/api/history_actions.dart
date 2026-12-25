import 'dart:async';
import 'package:petal/api/retryable_write.dart';
import 'package:petal/api/show_watch_writer.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/utils/watch_progress.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/utils/show_watch_plan.dart';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/api/offline_progress_sync.dart';
import 'package:petal/models/media_type.dart';

/// Manual edits use server-side snapshots; background playback keeps PUT state.
abstract final class HistoryActions {
  static final canUndo = ValueNotifier(false);
  static Future<void> Function()? _undo;
  static String? _profile;
  static bool _busy = false;

  static Future<T> exclusive<T>(Future<T> Function() action) async {
    if (_busy) throw StateError('A history update is already in progress.');
    _busy = true;
    OfflineProgressSync.instance.suspend();
    try {
      await OfflineProgressSync.instance.settle();
      return await action();
    } finally {
      OfflineProgressSync.instance.resume();
      _busy = false;
    }
  }

  static Future<void> setProgress(int id, MediaType type, double completion,
      {int? season, int? episode, bool refresh = true}) =>
      _edit(id, type, completion == 0 ? 'reset' : 'set',
          season: season, episode: episode, completion: completion, refresh: refresh);

  static Future<void> rewatch(int id, MediaType type,
      {int? season, int? episode}) =>
      _edit(id, type, 'rewatch', season: season, episode: episode);

  static Future<void> markThrough(int id, ShowEpisodeTarget target) async {
    final profile = BackendApi.profileCacheKey;
    final profileId = BackendApi.authState.selectedProfile?.id;
    if (profile == null || profileId == null) throw StateError('Select a profile first.');
    final plan = await ShowWatchPlan.load(await TMDB.tvShow(id), through: target,
      loadSeason: (n) { _checkProfile(profile); return TMDB.tvSeason(id, n); });
    if (!plan.contains(target)) throw StateError('Episode air date could not be verified.');
    await exclusive(() async {
      _checkProfile(profile);
      final history = await BackendApi.watchHistory();
      _checkProfile(profile);
      final row = history.where((h) => h.mediaType == MediaType.show && h.tmdbId == id).firstOrNull;
      final missing = ShowWatchPlan.missing(plan, row?.episodes ?? const [], 1);
      if (missing.isEmpty) return;
      canUndo.value = false;
      _undo = null;
      try {
        await ShowWatchWriter.save(profile: profile, profileId: profileId, id: id, targets: missing, completion: 1);
        for (final ep in missing) {
          _checkProfile(profile);
          final download = DownloadManager.find(tmdbId: id, season: ep.season, episode: ep.episode);
          if (download == null) continue;
          await OfflineProgressSync.instance.discard(profileKey: profile, mediaId: id, season: ep.season, episode: ep.episode);
          _checkProfile(profile);
          await DownloadManager.setPlaybackProgress(download.id, 1, sync: false);
        }
      } finally {
        BackendCache.invalidateProgress(profileKey: profile);
        if (profile == BackendApi.profileCacheKey) await _refresh();
      }
    });
  }

  static Future<void> startTitleRewatch(int id, MediaType type) async {
    if (_busy) throw StateError('A history update is already in progress.');
    final profile = BackendApi.profileCacheKey;
    final profileId = BackendApi.authState.selectedProfile?.id;
    if (profile == null || profileId == null) throw StateError('Select a profile first.');
    _busy = true;
    OfflineProgressSync.instance.suspend();
    try {
      await OfflineProgressSync.instance.settle();
      await DownloadManager.load();
      _checkProfile(profile);
      final downloads = DownloadManager.items.value
          .where((d) => d.tmdbId == id && d.isShow == (type == MediaType.show))
          .toList();
      final before = {for (final d in downloads) d.id: d.playbackProgress};
      final response = await retryableWrite((options) => BackendApi.dio.post(
        '${Api.ServerUrl}/track/bulk/$profileId/rewatch/${type == MediaType.movie ? 'movie' : 'show'}/$id',
        options: options));
      final editId = response.data['result']['edit_id'] as String;
      _profile = profile;
      final undoKey = newRequestKey();
      _undo = () async {
        _checkProfile(profile);
        if (OfflineProgressSync.instance.hasPendingTitle(
            profileKey: profile, mediaId: id, isShow: type == MediaType.show) ||
            DownloadManager.items.value.any((d) => before.containsKey(d.id) &&
                d.playbackProgress > .0001)) {
          throw StateError('New playback exists. Undo would overwrite it.');
        }
        await retryableWrite((options) => BackendApi.dio.post(
          '${Api.ServerUrl}/track/bulk/$profileId/undo/$editId',
          options: options), requestKey: undoKey);
        _checkProfile(profile);
        for (final d in DownloadManager.items.value.where((d) => before.containsKey(d.id))) {
          await DownloadManager.setPlaybackProgress(d.id, before[d.id]!, sync: false);
        }
        BackendCache.invalidateProgress(profileKey: profile);
      };
      canUndo.value = true;
      await OfflineProgressSync.instance.discardTitle(
          profileKey: profile, mediaId: id, isShow: type == MediaType.show);
      _checkProfile(profile);
      BackendCache.invalidateProgress(profileKey: profile);
      for (final d in downloads) {
        await DownloadManager.setPlaybackProgress(d.id, 0, sync: false);
      }
      await _refresh();
    } finally {
      OfflineProgressSync.instance.resume();
      _busy = false;
    }
  }

  static Future<void> remove(int id, MediaType type,
      {int? season, int? episode}) =>
      _edit(id, type, 'delete', season: season, episode: episode);

  static Future<void> deleteWatch(int id, MediaType type, int index, DateTime at,
      {int? season, int? episode}) =>
      _edit(id, type, 'delete_watch', season: season, episode: episode,
          index: index, at: at);

  static void _checkProfile(String profile) {
    if (BackendApi.profileCacheKey != profile) throw StateError('Profile changed.');
  }

  static Future<void> _edit(int id, MediaType type, String action, {
    int? season, int? episode, double? completion, int? index, DateTime? at,
    bool refresh = true,
  }) async {
    if (_busy) throw StateError('A history update is already in progress.');
    final profile = BackendApi.profileCacheKey;
    final profileId = BackendApi.authState.selectedProfile?.id;
    if (profile == null || profileId == null) throw StateError('Select a profile first.');
    _busy = true;
    OfflineProgressSync.instance.suspend();
    try {
      await OfflineProgressSync.instance.settle();
      _checkProfile(profile);
      final url = '${Api.ServerUrl}/track/history/$profileId/${type.toBackendSafe}/$id';
      final target = <String, dynamic>{
        if (season != null) 'season': season,
        if (episode != null) 'episode': episode,
      };
      final download = DownloadManager.find(tmdbId: id, season: season, episode: episode);
      final localProgress = download?.playbackProgress;
      double? editedLocalProgress;
      final response = await retryableWrite((options) => BackendApi.dio.post('$url/edit', options: options, data: {
        ...target, 'action': action,
        if (completion != null) 'completion': completion,
        if (index != null) 'watch_index': index,
        if (at != null) 'watched_at': at.toUtc().millisecondsSinceEpoch ~/ 1000,
      }));
      final editId = response.data['result']['edit_id'] as String;
      _profile = profile;
      final undoKey = newRequestKey();
      _undo = () async {
        _checkProfile(profile);
        final currentDownload = DownloadManager.find(tmdbId: id, season: season, episode: episode);
        if (OfflineProgressSync.instance.hasPending(profileKey: profile, mediaId: id, season: season, episode: episode) ||
            (currentDownload != null && editedLocalProgress != null &&
              (currentDownload.playbackProgress - editedLocalProgress).abs() > .0001)) {
          throw StateError('New offline progress exists. Undo would overwrite it.');
        }
        await retryableWrite((options) => BackendApi.dio.post(
          '${Api.ServerUrl}/track/history/$profileId/undo/$editId', options: options), requestKey: undoKey);
        _checkProfile(profile);
        BackendCache.invalidateProgress(profileKey: profile);
        if (download != null && localProgress != null) {
          await DownloadManager.setPlaybackProgress(download.id, localProgress, sync: false);
        }
      };
      canUndo.value = true;
      await OfflineProgressSync.instance.discard(
        profileKey: profile, mediaId: id, season: season, episode: episode);
      _checkProfile(profile);
      BackendCache.invalidateProgress(profileKey: profile);
      if (download != null) {
        final state = response.data['result']['state'] as Map?;
        double saved = 0;
        if (state != null && type == MediaType.movie) {
          saved = (state['completion'] as num?)?.toDouble() ?? 0;
        } else if (state != null) {
          final raw = state['episodes'];
          final episodes = raw is String ? jsonDecode(raw) as List : raw as List;
          for (final value in episodes) {
            if (value['season'] == season && value['episode'] == episode) {
              saved = (value['completion'] as num).toDouble();
              break;
            }
          }
        }
        editedLocalProgress = saved;
        await DownloadManager.setPlaybackProgress(download.id, saved, sync: false);
      }
      if (action == 'set' && WatchProgress.isWatched(completion ?? 0)) unawaited(UserLibrary.removeWatched(id, type));
      if (refresh) await _refresh();
    } finally {
      OfflineProgressSync.instance.resume();
      _busy = false;
    }
  }

  static Future<void> _refresh() => Future.wait([
    BackendCache.fetchWatchHistory(force: true),
    BackendCache.fetchContinueWatching(force: true),
  ]);

  static String errorMessage(Object error) {
    if (error is StateError) return error.message.toString();
    if (error is DioException) {
      if (error.response?.statusCode == 409 && error.response?.headers.value('Retry-After') != null) {
        return 'Request outcome is pending. Refresh history before another edit.';
      }
      if (error.response?.statusCode == 409) return 'History changed or Undo expired. Refresh before editing again.';
      if (error.response?.statusCode == 404) return 'History editing is unavailable. The updated backend must be deployed first.';
    }
    return 'Could not update history. Please try again.';
  }

  static Future<void> undo() async {
    if (_busy || _undo == null) return;
    if (_profile != BackendApi.profileCacheKey) {
      _undo = null;
      canUndo.value = false;
      throw StateError('This undo belongs to another profile.');
    }
    _busy = true;
    OfflineProgressSync.instance.suspend();
    try {
      await OfflineProgressSync.instance.settle();
      await _undo!();
      _undo = null;
      canUndo.value = false;
      await _refresh();
    } finally {
      OfflineProgressSync.instance.resume();
      _busy = false;
    }
  }
}
