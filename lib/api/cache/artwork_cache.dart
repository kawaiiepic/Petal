import 'dart:async';
import 'dart:collection';
import 'dart:io' as io;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file/file.dart' as fs;
import 'package:file/local.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// One disk cache for cards, badges, logos and the full-size artwork views.
abstract final class ArtworkCache {
  static const maxFiles = 2000;
  static const maxBytes = 256 * 1024 * 1024;
  static BaseCacheManager get manager =>
      CachedNetworkImageProvider.defaultCacheManager;

  // Scheduling hint only. The actual disk key remains the unmodified URL.
  static String decorationKey(String url) => 'decoration:$url';

  static Future<io.File> logoFile(String url) {
    // Keep listening after a stale hit so the refresh still updates the disk.
    final first = Completer<io.File>();
    manager
        .getFileStream(url, key: decorationKey(url))
        .listen(
          (event) {
            if (event is FileInfo && !first.isCompleted)
              first.complete(event.file);
          },
          onError: (Object error, StackTrace stack) {
            if (!first.isCompleted) first.completeError(error, stack);
          },
          onDone: () {
            if (!first.isCompleted)
              first.completeError(StateError('Missing logo'));
          },
        );
    return first.future;
  }

  static Future<void> initialize({FileService? fileService}) async {
    if (kIsWeb) return;
    try {
      final root = await getApplicationCacheDirectory();
      final directory = await io.Directory(p.join(root.path, 'artwork-v1'))
          .create(recursive: true);
      CachedNetworkImageProvider.defaultCacheManager = _ArtworkManager(
        directory,
        fileService,
      );
    } on Object catch (error) {
      // Cache storage is optional. Keep the package default if unavailable.
      debugPrint('Could not initialize artwork cache: $error');
    }
  }

  static Future<void> clear() async {
    PaintingBinding.instance.imageCache.clear();
    final current = manager;
    await current.emptyCache();
    // Also remove entries left by older Petal versions.
    if (!identical(current, DefaultCacheManager())) {
      await DefaultCacheManager().emptyCache();
    }
  }
}

class _ArtworkManager extends CacheManager with ImageCacheManager {
  _ArtworkManager(io.Directory directory, FileService? fileService)
    : super(
        Config(
          'petalArtworkV1',
          fileService: fileService ?? HttpFileService(),
          maxNrOfCacheObjects: ArtworkCache.maxFiles,
          fileSystem: _ArtworkFiles(directory.path),
          repo: ArtworkIndex(io.File(p.join(directory.path, 'index.json'))),
        ),
      );

  final _waiting = Queue<Completer<void>>();
  int _active = 0;

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) async* {
    if (key != ArtworkCache.decorationKey(url)) {
      yield* super.getFileStream(
        url,
        key: key,
        headers: headers,
        withProgress: withProgress,
      );
      return;
    }
    // Don't make cached logos wait behind network work. Keep at most two
    // decoration downloads in the shared ten-request image downloader.
    final cached = await getFileFromCache(url);
    if (cached != null) {
      yield cached;
      if (cached.validTill.isAfter(DateTime.now())) return;
    }
    if (_active < 2) {
      _active++;
    } else {
      final slot = Completer<void>();
      _waiting.add(slot);
      await slot.future;
    }
    try {
      final stream = super.getFileStream(
        url,
        headers: headers,
        withProgress: withProgress,
      );
      await for (final event in stream) {
        if (cached != null &&
            event is FileInfo &&
            event.source == FileSource.Cache)
          continue;
        yield event;
      }
    } finally {
      if (_waiting.isEmpty) {
        _active--;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }
}

class _ArtworkFiles implements FileSystem {
  final fs.Directory directory;
  _ArtworkFiles(String path)
    : directory = const LocalFileSystem().directory(path);

  @override
  Future<fs.File> createFile(String name) async {
    if (p.basename(name) != name || name == '..' || name == '.') {
      throw ArgumentError.value(name, 'name');
    }
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory.childFile(name);
  }
}

/// Let CacheManager remove both files and index entries in its cleanup pass.
class ArtworkIndex extends JsonCacheInfoRepository {
  final int byteLimit;
  ArtworkIndex(io.File file, {this.byteLimit = ArtworkCache.maxBytes})
    : super.withFile(file);

  @override
  Future<List<CacheObject>> getObjectsOverCapacity(int capacity) async {
    final entries = await getAllObjects();
    entries.sort((a, b) => b.touched!.compareTo(a.touched!));
    var remaining = byteLimit;
    var slots = capacity;
    final evict = <CacheObject>[];
    for (final entry in entries) {
      final bytes = entry.length ?? 0;
      if (slots <= 0 || bytes > remaining) {
        evict.add(entry);
      } else {
        remaining -= bytes;
        slots--;
      }
    }
    return evict;
  }
}
