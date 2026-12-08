import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/upcoming_item.dart';
import 'package:petal/models/media_type.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class DeviceReleaseAlerts {
  static const _channel = MethodChannel('petal/release-alerts');
  static bool get supported => !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);
  static Future<bool> enabled(String profile) async =>
      (await SharedPreferences.getInstance()).getBool('deviceReleaseAlerts:$profile') ?? false;

  static Future<bool> setEnabled(String profile, bool value) async {
    if (value && await _channel.invokeMethod<bool>('authorize') != true) return false;
    if (BackendApi.profileCacheKey != profile) return false;
    await (await SharedPreferences.getInstance()).setBool('deviceReleaseAlerts:$profile', value);
    if (!value) await clear();
    return true;
  }

  static Future<void> clear() async {
    if (supported) await _channel.invokeMethod<void>('schedule', <Object>[]);
  }

  static Future<void> sync(String profile, List<UpcomingItem> items) async {
    if (!supported || !await enabled(profile) || BackendApi.profileCacheKey != profile) return;
    final rows = releaseSchedule(items, DateTime.now());
    // iOS keeps at most 64 pending local notifications.
    await _channel.invokeMethod<void>('schedule', defaultTargetPlatform == TargetPlatform.iOS
        ? rows.take(64).toList() : rows);
  }

  static List<Map<String, Object>> releaseSchedule(List<UpcomingItem> items, DateTime now) {
    final seen = <String>{};
    final rows = <Map<String, Object>>[];
    for (final item in items) {
      final date = item.airDate;
      final time = DateTime(date.year, date.month, date.day, 9);
      if (!time.isAfter(now) || !seen.add(item.releaseKey)) continue;
      final episode = 'S${item.season} E${item.episode}';
      final name = item.episodeName.trim();
      rows.add({
        'id': item.releaseKey,
        'time': time.millisecondsSinceEpoch,
        'title': item.showName,
        'body': item.type == MediaType.movie ? 'Movie released today'
            : name.isEmpty ? episode : '$episode · $name',
      });
    }
    rows.sort((a, b) => (a['time'] as int).compareTo(b['time'] as int));
    return rows;
  }
}
