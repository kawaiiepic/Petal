// Run explicitly with flutter test benchmark/metadata_lookup_test.dart.
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/tmdb/tmdb.dart';

import '../test/support/recording_adapter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('warm show metadata lookups', () async {
    final adapter = RecordingAdapter()
      ..respond = (_) => jsonBody({
        'id': 42,
        'name': 'Benchmark',
        'images': {
          'posters': List.generate(50, (i) => {'file_path': '/$i.jpg'}),
        },
      });
    BackendApi.dio = Dio()..httpClientAdapter = adapter;
    TMDB.clearCache();
    Future<int> batch() async {
      var count = 0;
      final timer = Stopwatch()..start();
      for (var i = 0; i < 5000; i++) {
        count += (await TMDB.tvShow(42)).images!.posters.length;
      }
      timer.stop();
      expect(count, 250000);
      return timer.elapsedMicroseconds;
    }

    await batch(); // Warm the request cache and JIT before measuring.
    final samples = [for (var i = 0; i < 7; i++) await batch()]..sort();
    expect(adapter.requests, hasLength(1));
    print('5000 warm lookups: median ${samples[3]} us; samples $samples');
  });
}
