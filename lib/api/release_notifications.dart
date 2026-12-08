import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/app/petal_app.dart';
import 'package:petal/models/upcoming_item.dart';
import 'package:petal/utils/app_notifications.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract final class ReleaseNotifications {
  static Future<bool> enabled(String profile) async =>
      (await SharedPreferences.getInstance()).getBool('releaseAlerts:$profile') ?? false;

  static Future<void> setEnabled(String profile, bool value) async {
    await (await SharedPreferences.getInstance()).setBool('releaseAlerts:$profile', value);
  }

  static Future<void> notify(String profile, List<UpcomingItem> items) async {
    final today = DateTime.now();
    final released = items.where((item) => item.releasesOn(today));
    if (released.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('releaseAlerts:$profile') != true ||
        BackendApi.profileCacheKey != profile ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        PetalApp.rootNavigatorKey.currentContext == null) return;

    final day = '${today.year}-${today.month}-${today.day}';
    final key = 'releaseAlertsSeen:$profile';
    final saved = prefs.getStringList(key) ?? const <String>[];
    final seen = saved.isNotEmpty && saved.first == day
        ? saved.skip(1).toSet() : <String>{};
    final titles = [for (final item in released)
      if (seen.add(item.releaseKey)) item.notificationLabel];
    if (titles.isEmpty) return;
    AppNotifications.sendNotification(
      const Text('Released today'),
      Text([...titles.take(3), if (titles.length > 3) '+${titles.length - 3} more'].join('\n')),
    );
    await prefs.setStringList(key, [day, ...seen]);
  }
}
