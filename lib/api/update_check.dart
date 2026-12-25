import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef AppUpdate = ({String version, String current, String url});

/// Looks for a newer published release, at most once a day.
abstract final class UpdateCheck {
  static const _checked = 'update.checked', _latest = 'update.latest';
  static const _releases = 'https://github.com/kawaiiepic/Petal/releases';

  static List<int>? _parse(String version) {
    final match = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)$').firstMatch(version.trim());
    return match == null ? null : [for (var i = 1; i <= 3; i++) int.parse(match[i]!)];
  }

  static bool isNewer(String candidate, String current) {
    final a = _parse(candidate), b = _parse(current);
    if (a == null || b == null) return false;
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  static final available = ValueNotifier<AppUpdate?>(null);

  /// Runs apart from the notification feed, which must not wait for GitHub.
  static Future<void> refresh() async => available.value = await check();

  /// Null when up to date, offline or unsupported. iOS updates via TestFlight.
  static Future<AppUpdate?> check({DateTime? now}) async {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.iOS) return null;
    try {
      final current = (await PackageInfo.fromPlatform()).version;
      final prefs = await SharedPreferences.getInstance();
      final time = (now ?? DateTime.now()).millisecondsSinceEpoch;
      var latest = prefs.getString(_latest);
      final age = time - (prefs.getInt(_checked) ?? 0);
      if (latest == null || age < 0 || age > const Duration(days: 1).inMilliseconds) {
        try {
          // The latest endpoint already excludes drafts and prereleases.
          final response = await BackendApi.dio.get(
            'https://api.github.com/repos/kawaiiepic/Petal/releases/latest',
            options: Options(receiveTimeout: const Duration(seconds: 10)));
          final data = response.data is String ? jsonDecode(response.data as String) : response.data;
          final tag = data is Map ? data['tag_name'] : null;
          if (tag is String && _parse(tag) != null) {
            latest = tag;
            await prefs.setString(_latest, tag);
            await prefs.setInt(_checked, time);
          }
        } on DioException {
          // Keep the last known release.
        }
      }
      if (latest == null || !isNewer(latest, current)) return null;
      final version = latest.startsWith('v') ? latest.substring(1) : latest;
      return (version: version, current: current, url: '$_releases/tag/$latest');
    } catch (_) {
      return null;
    }
  }
}
