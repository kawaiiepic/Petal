import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Linux desktop sessions do not always provide a Secret Service keyring.
/// OpenAI's local-client flow permits owner-only, atomically written files.
/// Keep native secure storage on other platforms.
class AiCredentialStore {
  const AiCredentialStore();
  static const _native = FlutterSecureStorage();
  static const _keys = {
    'petal.ai.chatgpt.profiles.v1': 'profiles.json',
    'petal.ai.chatgpt.active.v1': 'active.txt',
  };

  Future<void> _chmod(String path, String mode) async {
    final result = await Process.run('chmod', [mode, '--', path]);
    if (result.exitCode != 0) {
      throw const FileSystemException('Unable to protect AI credentials');
    }
  }

  Future<void> _checkOwner(String path, String mode) async {
    final uid = await Process.run('id', ['-u']);
    final stat = await Process.run('stat', ['-c', '%u:%a', '--', path]);
    if (uid.exitCode != 0 || stat.exitCode != 0 ||
        (stat.stdout as String).trim() !=
          '${(uid.stdout as String).trim()}:$mode') {
      throw const FileSystemException('AI credential permissions are unsafe');
    }
  }

  Future<Directory> _directory() async {
    final env = Platform.environment;
    final xdg = env['XDG_DATA_HOME'];
    final home = env['HOME'];
    final root = xdg != null && xdg.startsWith('/')
        ? xdg
        : home != null && home.startsWith('/') ? '$home/.local/share' : null;
    if (root == null) {
      throw const FileSystemException('No private Linux data directory');
    }
    final dir = Directory('$root/petal-ai');
    final type = await FileSystemEntity.type(dir.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      await dir.create(recursive: true);
    } else if (type != FileSystemEntityType.directory) {
      throw const FileSystemException('Invalid AI credential directory');
    }
    // Reject an existing directory owned by another user. chmod cannot
    // repair ownership and must not follow a symlink.
    final uid = await Process.run('id', ['-u']);
    final owner = await Process.run('stat', ['-c', '%u', '--', dir.path]);
    if (uid.exitCode != 0 || owner.exitCode != 0 ||
        (uid.stdout as String).trim() != (owner.stdout as String).trim()) {
      throw const FileSystemException('AI credential directory is not owned by this user');
    }
    await _chmod(dir.path, '700');
    await _checkOwner(dir.path, '700');
    return dir;
  }

  Future<File> _file(String key) async {
    final name = _keys[key];
    if (name == null) throw ArgumentError('Unknown AI credential key');
    final dir = await _directory();
    final file = File('${dir.path}/$name');
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type != FileSystemEntityType.notFound) {
      if (type != FileSystemEntityType.file) {
        throw const FileSystemException('Invalid AI credential file');
      }
      await _checkOwner(file.path, '600');
    }
    return file;
  }

  Future<String?> read({required String key}) async {
    if (!Platform.isLinux) return _native.read(key: key);
    final file = await _file(key);
    return await file.exists() ? file.readAsString() : null;
  }

  Future<void> write({required String key, required String value}) async {
    if (!Platform.isLinux) {
      await _native.write(key: key, value: value);
      return;
    }
    final file = await _file(key);
    final tempDir = await file.parent.createTemp('.write-');
    try {
      await _chmod(tempDir.path, '700');
      await _checkOwner(tempDir.path, '700');
      final temporary = File('${tempDir.path}/credentials');
      await temporary.create(exclusive: true);
      await _chmod(temporary.path, '600');
      await _checkOwner(temporary.path, '600');
      await temporary.writeAsString(value, flush: true);
      await temporary.rename(file.path);
    } finally {
      await tempDir.delete(recursive: true);
    }
  }

  Future<void> delete({required String key}) async {
    if (!Platform.isLinux) {
      await _native.delete(key: key);
      return;
    }
    final file = await _file(key);
    if (await file.exists()) await file.delete();
  }
}
