import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/tmdb/metadata_request_queue.dart';
import 'package:petal/api/cache/async_cache.dart';

void main() {
  test('Retry-After supports seconds and HTTP dates', () {
    expect(MetadataRequestQueue.retryDelay('10'), const Duration(milliseconds: 10250));
    expect(MetadataRequestQueue.retryDelay('Wed, 02 Dec 2026 12:00:10 GMT',
      now: DateTime.utc(2026, 12, 2, 12)), const Duration(milliseconds: 10250));
    expect(MetadataRequestQueue.retryDelay(null), const Duration(seconds: 5));
  });
  test('limits concurrent metadata reads', () async {
    final queue = MetadataRequestQueue(maxConcurrent: 2);
    final release = Completer<void>();
    var active = 0, peak = 0;
    final work = List.generate(5, (_) => queue.read(() async {
      active++; if (active > peak) peak = active;
      await release.future; active--; return true;
    }));
    await Future<void>.delayed(Duration.zero);
    expect(active, 2);
    release.complete();
    await Future.wait(work);
    expect(peak, 2);
  });
  test('poster metadata jumps ahead of queued decoration work', () async {
    final queue = MetadataRequestQueue(maxConcurrent: 2);
    final release = Completer<void>();
    final started = <int>[];
    final badges = List.generate(3, (index) => queue.read(() async {
      started.add(index);
      await release.future;
    }, decoration: true));
    await queue.read(() async => started.add(10));
    expect(started, [0, 10]);
    release.complete();
    await Future.wait(badges);
    expect(started, [0, 10, 1, 2]);
  });
  test('long cooldown avoids further upstream calls', () async {
    final queue = MetadataRequestQueue(maxWait: Duration.zero);
    var calls = 0;
    Future<int> fetch() async {
      calls++;
      final options = RequestOptions(path: '/tmdb/proxy');
      throw DioException(requestOptions: options, response: Response(
        requestOptions: options, statusCode: 429, headers: Headers.fromMap({'retry-after':['60']})));
    }
    await expectLater(queue.read(fetch), throwsA(isA<DioException>()));
    await expectLater(queue.read(fetch), throwsA(isA<DioException>()));
    expect(calls, 1);
  });
  test('partial metadata can use shorter cache expiry', () async {
    var now = DateTime.utc(2026);
    final cache = AsyncCache<String, int>(ttl: const Duration(hours: 6), now: () => now);
    expect(await cache.get('title', () async => 1, ttlFor: (_) => const Duration(minutes: 2)), 1);
    now = now.add(const Duration(minutes: 3));
    expect(await cache.get('title', () async => 2), 2);
  });
}
