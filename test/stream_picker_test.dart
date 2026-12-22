import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/api_cache.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/stream_api.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/pages/streams_page.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:sizer/sizer.dart';

import 'design_flows_test.dart' show app;
import 'support/recording_adapter.dart';

void main() {
  final adapter = RecordingAdapter();
  var failProviders = false;
  var failList = false;
  setUpAll(() {
    BackendApi.dio = Dio()..httpClientAdapter = adapter;
    BackendApi.authState.setLoggedIn({'id': 'viewer'});
    adapter.respond = (request) {
      final path = request.uri.path;
      if (path == '/tmdb/proxy')
        return jsonBody({'title': 'Movie', 'id': 41, 'imdb_id': 'tt001'});
      if (path == '/addons') {
        if (failList) return jsonBody({}, status: 503);
        return jsonBody({
          'result': [
            for (final id in ['garden', 'cinema', 'archive'])
              {
                'id': id,
                'user_id': 'viewer',
                'resources': ['stream'],
                'manifest_url': 'https://$id.example.org/manifest.json',
              },
          ],
        });
      }
      final id = request.uri.host.split('.').first;
      if (path == '/manifest.json') return jsonBody({'name': id});
      if (failProviders && id == 'garden') return jsonBody({}, status: 503);
      return jsonBody({
        'streams': [
          if (id == 'garden') ...[
            {'name': 'Empty', 'url': ''},
            {'name': false, 'url': 'https://example.org/invalid'},
            {
              'name': 'Garden 4K',
              'url': 'https://example.org/movie.mkv',
              'title': 'Movie.mkv\nEnglish • 4 GB',
            },
          ],
          if (id == 'cinema')
            {'name': 'Cinema HD', 'url': 'https://example.org/movie.mp4'},
          if (id == 'archive')
            {'name': 'Open Archive', 'externalUrl': 'https://example.org/page'},
        ],
      });
    };
  });
  setUp(() {
    failProviders = false;
    failList = false;
    ApiCache.invalidateAddons();
    TMDB.clearCache();
  });
  test('a failed add-on lookup is retryable and a broken provider preserves working results', () async {
    failList = true;
    await expectLater(
      StreamApi.discover('tt001', null),
      throwsA(isA<DioException>()),
    );
    failList = false;
    failProviders = true;
    final partial = await StreamApi.discover('tt001', null);
    expect(partial.failed, 1);
    expect(partial.providers, 3);
    expect(partial.streams.map((s) => s.name), ['Cinema HD', 'Open Archive']);
    failProviders = false;
    final success = await StreamApi.discover('tt001', null);
    expect(success.failed, 0);
    expect(success.streams.length, 3);
  });
  testWidgets(
    'picker filters by provider and downloads exclude external pages',
    (tester) async {
      await tester.pumpWidget(
        app(
          const TvLayout(
            screenType: ScreenType.mobile,
            child: StreamsPage(movieId: 41),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 sources'), findsOneWidget);
      expect(find.text('Open Archive'), findsOneWidget);
      await tester.tap(find.text('All add-ons'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('garden'));
      await tester.pumpAndSettle();
      expect(find.text('Garden 4K'), findsOneWidget);
      expect(find.text('1 of 3 sources'), findsOneWidget);
      expect(find.text('Cinema HD'), findsNothing);
      await tester.tap(find.text('garden'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All add-ons'));
      await tester.pumpAndSettle();
      expect(find.text('Cinema HD'), findsOneWidget);
      await tester.pumpWidget(
        app(
          const TvLayout(
            screenType: ScreenType.mobile,
            child: StreamsPage(movieId: 41, download: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Choose a download'), findsOneWidget);
      expect(find.text('2 sources'), findsOneWidget);
      expect(find.text('Open Archive'), findsNothing);
      expect(find.text('archive'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
