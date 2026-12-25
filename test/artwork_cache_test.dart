import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/cache/artwork_cache.dart';
import 'package:petal/utils/thumbnail_url.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.root);
  final String root;
  @override
  Future<String> getApplicationCachePath() async => '$root/cache';
  @override
  Future<String> getTemporaryPath() async => '$root/tmp';
  @override
  Future<String> getApplicationSupportPath() async => '$root/support';
}

class _Response implements FileServiceResponse {
  @override
  Stream<List<int>> get content => Stream.value([7, 8, 9]);
  @override
  int get contentLength => 3;
  @override
  int get statusCode => 200;
  @override
  String? get eTag => null;
  @override
  String get fileExtension => '.jpg';
  @override
  DateTime get validTill => DateTime.now().add(const Duration(days: 1));
}

class _Images extends FileService {
  final requests = <String>[];
  final release = Completer<void>();
  final started = Completer<void>();
  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    requests.add(url);
    if (requests.length == 2) started.complete();
    if (url.contains('badge')) await release.future;
    return _Response();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('thumbnail URLs preserve routing and never upscale or change third-party links', () {
    const original = 'https://image.tmdb.org/t/p/original/sample.jpg';
    const small = 'https://image.tmdb.org/t/p/w185/sample.jpg';
    expect(thumbnailUrl(original, 192), small);
    expect(thumbnailUrl(Api.proxyImage(original), 192), Api.proxyImage(small));
    expect(thumbnailUrl(small, 500), small);
    for (final url in [
      '$original?sig=secret',
      '$original.svg',
      'https://cdn.example/cover.png',
    ]) {
      expect(thumbnailUrl(url, 192), url);
      expect(thumbnailUrl(Api.proxyImage(url), 192), Api.proxyImage(url));
    }
  });

  test(
    'index evicts least recent files by both byte budget and entry count',
    () async {
      final root = await Directory.systemTemp.createTemp('petal-index');
      addTearDown(() => root.delete(recursive: true));
      final repo = ArtworkIndex(File('${root.path}/index.json'), byteLimit: 6);
      await repo.open();
      for (var i = 0; i < 4; i++) {
        await repo.insert(
          CacheObject(
            'image$i',
            relativePath: '$i.jpg',
            validTill: DateTime(2030),
            touched: DateTime(2020 + i),
            length: 3,
          ),
          setTouchedToNow: false,
        );
      }
      expect(
        (await repo.getObjectsOverCapacity(2000)).map((o) => o.key),
        unorderedEquals(['image0', 'image1']),
      );
      expect(await repo.getObjectsOverCapacity(1), hasLength(3));
      await repo.close();
    },
  );

  test('posters bypass queued badges; files survive restart, refresh stale-first and clear', () async {
    final root = await Directory.systemTemp.createTemp('petal-artwork');
    final paths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(root.path);
    addTearDown(() async {
      PathProviderPlatform.instance = paths;
      await ArtworkCache.manager.dispose();
      await root.delete(recursive: true);
    });
    final service = _Images();
    await ArtworkCache.initialize(fileService: service);
    final badges = Future.wait(
      List.generate(
        5,
        (i) => ArtworkCache.logoFile('https://example.org/badge$i'),
      ),
    );
    await service.started.future;
    const url = 'https://example.org/poster';
    final file = await ArtworkCache.manager.getSingleFile(url);
    expect(service.requests, hasLength(3));
    expect(service.requests.last, url);
    expect(file.path, startsWith('${root.path}/cache/'));
    service.release.complete();
    await badges;
    await ArtworkCache.manager.dispose();
    await ArtworkCache.initialize(fileService: service);
    expect((await ArtworkCache.manager.getSingleFile(url)).path, file.path);
    expect(service.requests.where((r) => r == url), hasLength(1));
    await ArtworkCache.manager.putFile(
      url,
      Uint8List.fromList([1]),
      maxAge: const Duration(days: -1),
    );
    final events = await ArtworkCache.manager
        .getFileStream(url)
        .where((e) => e is FileInfo)
        .cast<FileInfo>()
        .toList();
    expect(events.map((e) => e.source), [FileSource.Cache, FileSource.Online]);
    await ArtworkCache.clear();
    expect(await ArtworkCache.manager.getFileFromCache(url), isNull);
    expect(await events.last.file.exists(), isFalse);
  });
}
