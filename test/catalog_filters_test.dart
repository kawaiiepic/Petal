import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/api_cache.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/stream_api.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/pages/dashboard/search_results_page.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets(
    'built-in catalog supplies categories, search, and combined filters',
    (tester) async {
      final paths = <Uri>[];
      BackendApi.dio = Dio()
        ..httpClientAdapter = (RecordingAdapter()
          ..respond = (request) {
            if (!request.path.endsWith('/tmdb/proxy'))
              return jsonBody({'result': []});
            final path = Uri.parse(request.queryParameters['url'] as String);
            paths.add(path);
            if (path.path.startsWith('/genre/'))
              return jsonBody({
                'genres': [
                  {'id': 18, 'name': 'Drama'},
                ],
              });
            if (path.path.startsWith('/watch/'))
              return jsonBody({
                'results': [
                  {'provider_id': 8, 'provider_name': 'Netflix'},
                ],
              });
            return jsonBody({
              'results': [
                {
                  'id': 42,
                  'name': 'Example',
                  'genre_ids': [18],
                },
              ],
            });
          });
      await tester.runAsync(() async {
        final addons = await ApiCache.getCatalogAddons();
        expect(
          (await StreamApi.searchCatalogItems(
            'Example',
            addons,
          )).map((e) => e.type),
          containsAll(['movie', 'series']),
        );
      });
      final router = GoRouter(
        initialLocation: '/search',
        routes: [
          GoRoute(
            path: '/search',
            builder: (_, state) {
              final params = state.uri.queryParameters;
              return SearchResultsPage(
                query: params['q'] ?? '',
                filters: (
                  genre: int.tryParse(params['genre'] ?? ''),
                  provider: int.tryParse(params['provider'] ?? ''),
                ),
              );
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        Sizer(
          builder: (_, _, screen) => TvLayout(
            screenType: screen,
            child: ShadcnApp.router(
              routerConfig: router,
              theme: const ThemeData().copyWith(
                platform: () => TargetPlatform.linux,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Drama'), findsOneWidget);
      await tester.tap(find.byIcon(ios.CupertinoIcons.slider_horizontal_3));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(PetalCard, 'Search filters'), findsOneWidget);
      expect(find.byType(ios.CupertinoActionSheet), findsNothing);
      await tester.tap(find.text('All genres'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Drama').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('All providers'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Netflix'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(
        paths
            .where(
              (p) =>
                  p.queryParameters['with_genres'] == '18' &&
                  p.queryParameters['with_watch_providers'] == '8',
            )
            .map((p) => p.path),
        containsAll(['/discover/movie', '/discover/tv']),
      );
      await tester.tap(find.byIcon(ios.CupertinoIcons.slider_horizontal_3));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Drama').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Any genre'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.queryParameters['genre'],
        '18',
      );
      await tester.tap(find.byIcon(ios.CupertinoIcons.slider_horizontal_3));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(find.text('Drama'), findsOneWidget);
    },
  );
}
