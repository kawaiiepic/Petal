import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:petal/api/backend/library_api.dart';
import 'package:petal/models/media_type.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum LibraryStatus {
  hidden('Removed from Continue Watching'),
  hold('On hold'),
  dropped('Dropped');

  const LibraryStatus(this.label);
  final String label;
  static LibraryStatus? parse(Object? name) =>
      values.where((status) => status.name == name).firstOrNull;
}

/// Shelf overrides. Never modify the history used to resume playback.
///
/// Saved on this device, and synced when library rows from the server include a
/// `status` field (see docs/library_status_sync.md). Changes that have not been
/// sent stay pending, including everything set before the server supported it.
abstract final class LibraryStatuses {
  static String? _profile;
  static Future<void> _ready = Future.value();
  static final values = ValueNotifier<Map<String, LibraryStatus>>({});
  static final synced = ValueNotifier(false);
  static Set<String> _pending = {};
  static bool _sending = false;

  static Future<void> load(String? profile) {
    if (profile == _profile) return _ready;
    _profile = profile;
    values.value = {};
    synced.value = false;
    _pending = {};
    return _ready = _restore(profile);
  }

  static Future<void> _restore(String? profile) async {
    if (profile == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('library.status.$profile');
      if (profile != _profile || raw == null) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      values.value = {
        for (final row in data.entries)
          if (LibraryStatus.parse(row.value) case final status?) row.key: status,
      };
      _pending = (prefs.getStringList('library.status.pending.$profile') ??
          values.value.keys).toSet();
    } catch (_) {}
  }

  static LibraryStatus? get(int id, MediaType type) =>
      values.value['${type.name}:$id'];

  static Future<void> _save(String profile) async {
    final prefs = await SharedPreferences.getInstance();
    if (profile != _profile) return;
    final saved = await prefs.setString('library.status.$profile',
      jsonEncode(values.value.map((k, v) => MapEntry(k, v.name))));
    if (!saved) throw StateError('Not saved');
    await prefs.setStringList('library.status.pending.$profile', _pending.toList());
  }

  static Future<void> set(
    String profile, int id, MediaType type, LibraryStatus? status,
  ) async {
    await _ready;
    if (profile != _profile) return;
    final key = '${type.name}:$id';
    final before = values.value;
    final next = {...before}..remove(key);
    if (status != null) next[key] = status;
    values.value = next;
    _pending.add(key);
    try {
      await _save(profile);
    } catch (_) {
      if (identical(values.value, next)) values.value = before;
      rethrow;
    }
    if (synced.value) await _send(profile);
  }

  /// Apply server rows. Changes not sent yet win over the server's copy.
  static Future<void> merge(String profile, List<Map<String, dynamic>> rows) async {
    await _ready;
    if (profile != _profile || !rows.any((row) => row.containsKey('status'))) return;
    synced.value = true;
    final next = <String, LibraryStatus>{
      for (final row in rows)
        if (LibraryStatus.parse(row['status']) case final status?)
          '${row['media_type'] == 'show' ? 'show' : 'movie'}:${row['tmdb_id']}': status,
    };
    for (final key in _pending) {
      final local = values.value[key];
      if (local == null) { next.remove(key); } else { next[key] = local; }
    }
    if (!mapEquals(next, values.value)) values.value = next;
    try {
      await _save(profile);
    } catch (_) {}
    await _send(profile);
  }

  static Future<void> _send(String profile) async {
    if (_sending) return;
    _sending = true;
    try {
      for (final key in _pending.toList()) {
        if (profile != _profile) return;
        final [type, id] = key.split(':');
        final status = values.value[key];
        await LibraryApi.upsert(
          tmdbId: int.parse(id),
          mediaType: type == 'show' ? MediaType.show : MediaType.movie,
          status: (value: status?.name),
        );
        if (profile != _profile) return;
        // Keep it pending if it changed again while sending.
        if (values.value[key] == status) _pending.remove(key);
      }
    } catch (_) {
      // Offline: the next library refresh sends what is left.
    } finally {
      _sending = false;
      if (profile == _profile) await _save(profile).catchError((Object _) {});
    }
  }
}
