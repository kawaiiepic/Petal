import 'dart:async';
import 'package:petal/api/release_schedule.dart';
import 'package:petal/models/watch_history/watch_history_item.dart';
import 'package:petal/api/device_release_alerts.dart';
import 'package:petal/api/release_notifications.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/upcoming_item.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class UpcomingReleases {
  /// Releases from today through [lastDay].
  static final ValueNotifier<List<UpcomingItem>> items = ValueNotifier(
    const [],
  );
  /// Releases from the past week, including today.
  static final ValueNotifier<List<UpcomingItem>> recent = ValueNotifier(
    const [],
  );
  static final _schedule = ReleaseSchedule();
  static Timer? _nextBatch;
  static const daysAhead = 45;

  static DateTime lastDay(DateTime today) =>
      DateTime(today.year, today.month, today.day + daysAhead);

  static Future<void>? _inFlight;
  static String? _profileKey;

  static Future<void> fetch() {
    final key = BackendApi.profileCacheKey;
    if (_profileKey != key) {
      _profileKey = key;
      _inFlight = null;
      _nextBatch?.cancel();
      items.value = const [];
      recent.value = const [];
    }
    if (key == null) return Future.value();
    if (_inFlight != null) return _inFlight!;
    late final Future<void> request;
    request = _load(key).whenComplete(() {
      if (identical(_inFlight, request)) _inFlight = null;
    });
    return _inFlight = request;
  }

  static Future<void> _load(String profileKey) async {
    await Future.wait([
      BackendCache.fetchWatchHistory(),
      UserLibrary.load(),
    ]);
    if (profileKey != BackendApi.profileCacheKey) return;
    // Most recently watched first, so the shows you are following are covered
    // before older history and unstarted titles.
    DateTime seen(WatchHistoryItem h) => h.lastWatched ?? h.updatedAt;
    final shows = BackendCache.watchHistory.value
        .where((h) => h.mediaType == MediaType.show)
        .toList()
      ..sort((a, b) => seen(b).compareTo(seen(a)));
    final ids = {
      for (final item in shows) 'show:${item.tmdbId}',
      for (final title in UserLibrary.watchlistTitles())
        '${title.type.name}:${title.tmdbId}',
    };
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final from = DateTime(today.year, today.month, today.day - ReleaseSchedule.recentDays);
    final cutoff = lastDay(today);
    bool inRange(DateTime? day) =>
        day != null && !day.isBefore(from) && !day.isAfter(cutoff);
    await _schedule.load();
    final (:due, :more) = _schedule.select(ids, now: now, from: from, to: cutoff);
    final found = <UpcomingItem>[];
    var complete = true;
    await Future.wait(due.map((key) async {
      final [type, id] = key.split(':');
      try {
        found.addAll(type == 'movie'
            ? await _movie(key, int.parse(id), now, inRange)
            : await _show(key, int.parse(id), now, inRange));
      } catch (_) { complete = false; }
    }));
    if (due.isNotEmpty) _schedule.save().ignore();

    found.sort((a, b) => a.airDate.compareTo(b.airDate));
    if (profileKey != BackendApi.profileCacheKey) return;
    final upcoming = found.where((e) => !e.airDate.isBefore(today)).toList();
    items.value = upcoming;
    recent.value = found.where((e) => !e.airDate.isAfter(today)).toList();
    _nextBatch?.cancel();
    if (more && complete) {
      _nextBatch = Timer(const Duration(minutes: 1), () => fetch().ignore());
    }
    if (complete) await DeviceReleaseAlerts.sync(profileKey, upcoming);
    await ReleaseNotifications.notify(profileKey, upcoming);
  }

  static DateTime? _day(Object? raw) {
    final date = raw is String ? DateTime.tryParse(raw) : null;
    return date == null ? null : DateTime(date.year, date.month, date.day);
  }

  static String? _image(Object? path) => path is String && path.isNotEmpty
      ? Api.proxyImage('https://image.tmdb.org/t/p/w500$path')
      : null;

  static Future<List<UpcomingItem>> _movie(
    String key, int id, DateTime now, bool Function(DateTime?) inRange,
  ) async {
    final data = (await TMDB.tmdbApi('/movie/$id')).data as Map;
    final day = _day(data['release_date']);
    final released = day != null && day.isBefore(now);
    _schedule.record(key, (
      checked: now, next: released ? null : day, last: released ? day : null,
      ended: released,
    ));
    return [
      if (inRange(day))
        UpcomingItem(
          tmdbId: id, type: MediaType.movie,
          showName: data['title'] as String? ?? 'Movie',
          episodeName: '', season: 0, episode: 0, airDate: day!,
          image: _image(data['backdrop_path']) ?? _image(data['poster_path']),
        ),
    ];
  }

  static Future<List<UpcomingItem>> _show(
    String key, int id, DateTime now, bool Function(DateTime?) inRange,
  ) async {
    final data = (await TMDB.tmdbApi('/tv/$id')).data as Map;
    final next = data['next_episode_to_air'] as Map?;
    final last = data['last_episode_to_air'] as Map?;
    final check = (
      checked: now, next: _day(next?['air_date']), last: _day(last?['air_date']),
      ended: next == null && const {'Ended', 'Canceled'}.contains(data['status']),
    );
    // Only load episode lists for shows with something in range.
    final seasons = {
      if (inRange(check.next)) (next!['season_number'] as num?)?.toInt(),
      if (inRange(check.last)) (last!['season_number'] as num?)?.toInt(),
    }.nonNulls;
    final found = <UpcomingItem>[];
    for (final season in seasons) {
      final response = await TMDB.tmdbApi('/tv/$id/season/$season');
      for (final episode in (response.data['episodes'] as List? ?? const []).whereType<Map>()) {
        final day = _day(episode['air_date']);
        if (!inRange(day)) continue;
        found.add(UpcomingItem(
          tmdbId: id,
          showName: data['name'] as String? ?? 'Show',
          episodeName: episode['name'] as String? ?? 'Episode',
          season: (episode['season_number'] as num?)?.toInt() ?? season,
          episode: (episode['episode_number'] as num?)?.toInt() ?? 1,
          airDate: day!,
          image: _image(episode['still_path']) ?? _image(data['poster_path']),
        ));
      }
    }
    _schedule.record(key, check);
    return found;
  }
}
