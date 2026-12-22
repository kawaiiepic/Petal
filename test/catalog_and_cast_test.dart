import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/pages/actor_overview_page.dart';
import 'package:petal/pages/petal_catalog_page.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

import 'support/recording_adapter.dart';

Widget screen(Widget child) => glass.LiquidGlassWidgets.wrap(
  theme: glass.GlassThemeData.simple(quality: glass.GlassQuality.minimal),
  child: Sizer(
    builder: (_, _, _) => TvLayout(
      screenType: ScreenType.mobile,
      child: ShadcnApp(
        localizationsDelegates: const [
          ios.DefaultCupertinoLocalizations.delegate,
        ],
        home: child,
      ),
    ),
  ),
);

void main() {
  final adapter = RecordingAdapter();
  setUpAll(() => BackendApi.dio = Dio()..httpClientAdapter = adapter);
  setUp(() {
    TMDB.clearCache();
    adapter.requests.clear();
  });
  testWidgets(
    'catalog keeps the service while changing genres and recovers from no matches',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 760);
      addTearDown(tester.view.reset);
      adapter.respond = (request) {
        final uri = Uri.parse(request.queryParameters['url'] as String);
        if (uri.path.startsWith('/genre/'))
          return jsonBody({
            'genres': [
              {'id': 8, 'name': 'Adventure'},
            ],
          });
        if (uri.path.startsWith('/watch/'))
          return jsonBody({
            'results': [
              {'provider_id': 5, 'provider_name': 'Cinema Club'},
            ],
          });
        return jsonBody({
          'total_pages': 1,
          'results': [
            if (uri.queryParameters['with_genres'] == null)
              {'id': 7, 'title': 'A quiet night', 'release_date': '2025-02-18'},
          ],
        });
      };
      await tester.pumpWidget(screen(const PetalCatalogPage()));
      await tester.pumpAndSettle();
      expect(find.text('A quiet night'), findsOneWidget);
      expect(find.text('2025 · Movie'), findsOneWidget);
      expect(
        tester.widget<MediaCard>(find.byType(MediaCard)).target?.tmdbId,
        7,
      );
      await tester.tap(find.textContaining('All services'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'missing');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear search'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cinema Club'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All genres'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adventure'));
      await tester.pumpAndSettle();
      final params = Uri.parse(
        adapter.requests.last.queryParameters['url'] as String,
      ).queryParameters;
      expect(params['with_watch_providers'], '5');
      expect(params['with_genres'], '8');
      expect(find.text('Cinema Club'), findsOneWidget);
      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      expect(find.text('A quiet night'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'cast biography expands only when clipped and missing photos use initials',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 760);
      addTearDown(tester.view.reset);
      adapter.respond = (request) {
        final uri = Uri.parse(request.queryParameters['url'] as String);
        return jsonBody({
          'id': 1,
          'name': 'Alexandra Delacroix-Williams',
          'biography': uri.path.endsWith('/1')
              ? 'A Canadian actor.'
              : 'A long biography with many lines. ' * 15,
          'combined_credits': {
            'cast': [
              {'id': 2, 'media_type': 'movie', 'title': 'First role'},
              {'id': 3, 'media_type': 'tv', 'name': 'Second role'},
            ],
          },
        });
      };
      await tester.pumpWidget(screen(const ActorOverviewPage(personId: 1)));
      await tester.pumpAndSettle();
      expect(find.text('AD'), findsOneWidget);
      expect(find.text('Read more'), findsNothing);
      await tester.tap(find.text('TV Shows'));
      await tester.pumpAndSettle();
      expect(find.text('First role'), findsNothing);
      expect(find.text('Second role'), findsOneWidget);
      await tester.pumpWidget(screen(const ActorOverviewPage(personId: 2)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Read more'));
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
