// Upgrade-only cleanup of the retired chat integration. No network requests.
import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> clearRetiredCredentials() async {
  // Retry on later launches if the OS credential store is locked/unavailable.
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('petal.retiredCredentialsCleared.v1') == true) return;
    if (Platform.isLinux) {
      final xdg = Platform.environment['XDG_DATA_HOME'];
      final home = Platform.environment['HOME'];
      final root = xdg != null && xdg.startsWith('/') ? xdg
          : home != null && home.startsWith('/') ? '$home/.local/share' : null;
      if (root == null) return;
      final dir = '$root/petal-ai';
      final type = await FileSystemEntity.type(dir, followLinks: false);
      if (type == FileSystemEntityType.directory) {
        final uid = await Process.run('id', ['-u']);
        final owner = await Process.run('stat', ['-c', '%u', '--', dir]);
        if (uid.exitCode != 0 || owner.exitCode != 0 ||
            uid.stdout.toString().trim() != owner.stdout.toString().trim()) return;
        for (final name in ['profiles.json', 'active.txt']) {
          final path = '$dir/$name';
          final kind = await FileSystemEntity.type(path, followLinks: false);
          if (kind == FileSystemEntityType.file) {
            final fileOwner = await Process.run('stat', ['-c', '%u', '--', path]);
            if (fileOwner.exitCode != 0 || fileOwner.stdout.toString().trim() != uid.stdout.toString().trim()) return;
            await File(path).delete();
          } else if (kind != FileSystemEntityType.notFound) {
            return;
          }
        }
      } else if (type != FileSystemEntityType.notFound) {
        return;
      }
    } else {
      const storage = FlutterSecureStorage();
      for (final key in ['petal.ai.chatgpt.profiles.v1', 'petal.ai.chatgpt.active.v1']) {
        await storage.delete(key: key);
      }
    }
    for (final key in prefs.getKeys().where((key) => key.startsWith('petal.ai.')).toList()) {
      if (!await prefs.remove(key)) return;
    }
    await prefs.setBool('petal.retiredCredentialsCleared.v1', true);
  } catch (_) {
    // Do not block app startup or log credential material.
  }
}
