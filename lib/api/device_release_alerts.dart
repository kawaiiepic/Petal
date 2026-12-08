import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/upcoming_item.dart';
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
    final now = DateTime.now();
    final days = <int, Set<String>>{};
    for (final item in items) {
      final date = item.airDate;
      final time = DateTime(date.year, date.month, date.day, 9);
      if (time.isAfter(now)) {
        days.putIfAbsent(time.millisecondsSinceEpoch, () => <String>{}).add(item.notificationLabel);
      }
    }
    await _channel.invokeMethod<void>('schedule', [
      for (final day in days.entries)
        {'time': day.key, 'body': [...day.value.take(3),
          if (day.value.length > 3) '+${day.value.length - 3} more'].join('\n')},
    ]);
  }
}
