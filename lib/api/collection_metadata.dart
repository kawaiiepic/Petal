import 'dart:async';
import 'dart:convert';

import 'package:petal/api/api.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/tmdb_episode.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lightweight title and episode data shared by Home and Library. Never store
/// viewing progress, account information or full detail-page payloads here.
class CollectionMetadata {
  static final Map<String, Map<String, dynamic>> _data = {};
  static final Map<String, Future<Object>> _pending = {};
  static final _models = Expando<Object>();
  static SharedPreferences? _prefs;
  static Future<void>? _restore;
  static bool _restored = false;
  static Future<void> _saves = Future.value();
  static Timer? _saveTimer;
  static const _ttl = Duration(hours: 6);

  static String _key(int id, MediaType type) =>
      '${Api.ServerUrl}:${type.name}:$id';
  static Object _decode(Map<String, dynamic> row, MediaType type) {
    final json = row['data'] as Map<String, dynamic>;
    return _models[row] ??= row['episode'] == true
        ? TmdbEpisode.fromJson(json)
        : type == MediaType.show
        ? TmdbShow.fromJson(json)
        : TmdbMovie.fromJson(json);
  }

  // Decode only titles that actually come into view, not the entire index
  // during startup. A malformed entry is a miss, not a broken shelf.
  static Object? _peek(String key, MediaType type) {
    final row = _data[key];
    if (row == null) return null;
    try {
      return _decode(row, type);
    } catch (_) {
      _data.remove(key);
      return null;
    }
  }

  static Object? peek(int id, MediaType type) => _peek(_key(id, type), type);

  static Future<void> restore() {
    if (_restored) return Future.value();
    return _restore ??= _restoreFromDisk().whenComplete(() {
      _restored = true;
      _restore = null;
    });
  }

  static Future<void> _restoreFromDisk() async {
    try {
      final prefs = _prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('collection_metadata_v1');
      if (raw == null) return;
      final rows = jsonDecode(raw) as Map<String, dynamic>;
      for (final entry in rows.entries) {
        final row = entry.value;
        if (row is! Map<String, dynamic> ||
            row['saved_at'] is! int ||
            (row['episode'] == true) != entry.key.contains(':episode:'))
          continue;
        _data.putIfAbsent(entry.key, () => row);
      }
    } catch (_) {
      // Cache storage is optional.
    }
  }

  static Future<Object> get(int id, MediaType type) => _read(
    _key(id, type),
    type,
    '/${type == MediaType.show ? 'tv' : 'movie'}/$id',
  );

  static String _episodeKey(int id, int season, int number) =>
      '${_key(id, MediaType.show)}:episode:$season:$number';

  static TmdbEpisode? peekEpisode(int id, int season, int number) {
    return _peek(_episodeKey(id, season, number), MediaType.show)
        as TmdbEpisode?;
  }

  static Future<TmdbEpisode> episode(int id, int season, int number) async =>
      await _read(
        _episodeKey(id, season, number),
        MediaType.show,
        '/tv/$id/season/$season/episode/$number',
        episode: true,
      ) as TmdbEpisode;

  static Future<Object> _read(
    String key,
    MediaType type,
    String path, {
    bool episode = false,
  }) async {
    await restore();
    final cached = _peek(key, type);
    final row = _data[key];
    final saved = row?['saved_at'] as int? ?? 0;
    final ttl = row?['partial'] == true ? const Duration(minutes: 2) : _ttl;
    if (cached != null &&
        DateTime.now().millisecondsSinceEpoch - saved < ttl.inMilliseconds) {
      return cached;
    }
    return _pending.putIfAbsent(key, () async {
      try {
        // No images, credits, videos or recommendations appended.
        final response = await TMDB.tmdbApi(path);
        if (response.statusCode != 200) throw StateError('Title lookup failed');
        final data = Map<String, dynamic>.from(response.data as Map)
          ..removeWhere(
            (key, _) => !const {
              'id',
              'name',
              'title',
              'poster_path',
              'backdrop_path',
              'still_path',
              'number_of_episodes',
              'number_of_seasons',
              'seasons',
              'last_episode_to_air',
              'episode_run_time',
              'runtime',
              'season_number',
              'episode_number',
              'air_date',
              'first_air_date',
              'release_date',
              'networks',
            }.contains(key),
          );
        final next = <String, dynamic>{
          if (episode) 'episode': true,
          if (response.headers.value('X-Petal-Partial-Metadata') == '1')
            'partial': true,
          'saved_at': DateTime.now().millisecondsSinceEpoch,
          'data': data,
        };
        final result = _decode(next, type);
        _data[key] = next;
        // Bound storage and serialize writes so an older snapshot cannot win.
        while (_data.length > 1000) {
          _data.remove(_data.keys.first);
        }
        final prefs = _prefs;
        if (prefs == null) return result;
        _saveTimer?.cancel();
        _saveTimer = Timer(const Duration(milliseconds: 250), () {
          _saves = _saves.then((_) async {
            try {
              await prefs.setString(
                'collection_metadata_v1',
                jsonEncode(_data),
              );
            } catch (_) {}
          });
        });
        return result;
      } catch (_) {
        if (cached != null) return cached;
        rethrow;
      } finally {
        _pending.remove(key);
      }
    });
  }
}
