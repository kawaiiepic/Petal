import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart' show DefaultCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/pages/show_overview_page.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sizer/sizer.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets(
    'opening a finished series source picker does not start a rewatch',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      BackendApi.authState.setLoggedIn({'id': 'u'});
      BackendApi.authState.setProfile(
        Profile(id: 'p', userId: 'u', name: 'Viewer', createdAt: ''),
      );
      final adapter = RecordingAdapter();
      BackendApi.dio = Dio()..httpClientAdapter = adapter;
      adapter.respond = (request) {
        final path = request.uri.path;
        if (path.endsWith('/versions')) return jsonBody({}, status: 404);
        if (path.endsWith('/track/states/p')) {
          return jsonBody({
            'result': [
              {
                'media_type': 'show',
                'tmdb_id': 42,
                'updated_at': 1,
                'episodes': [
                  {'season': 1, 'episode': 1, 'completion': 1},
                ],
              },
            ],
          });
        }
        if (path.endsWith('/tmdb/proxy')) {
          final target = request.queryParameters['url'].toString();
          if (target.contains('/season/1')) {
            return jsonBody({
              '_id': '1',
              'name': 'Season 1',
              'season_number': 1,
              'episodes': [
                {
                  'id': 2,
                  'season_number': 1,
                  'episode_number': 1,
                  'air_date': '2020-01-01',
                  'name': 'Pilot',
                },
              ],
            });
          }
          return jsonBody({
            'id': 42,
            'name': 'Northbound',
            'number_of_episodes': 1,
            'seasons': [
              {
                'id': 1,
                'season_number': 1,
                'episode_count': 1,
                'name': 'Season 1',
              },
            ],
          });
        }
        return jsonBody({'result': []});
      };
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) =>
                const Scaffold(child: ShowOverviewPage(tmdbId: 42)),
          ),
          GoRoute(
            path: '/streams',
            builder: (_, state) => Text(state.uri.toString()),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        Sizer(
          builder: (_, _, _) => ShadcnApp.router(
            localizationsDelegates: const [
              DefaultCupertinoLocalizations.delegate,
            ],
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rewatch S1 · E1'), findsOneWidget);
      final source = find.text('Source · S1 E1');
      await tester.ensureVisible(source);
      await tester.tap(source);
      await tester.pumpAndSettle();
      expect(find.text('/streams?show=42&s=1&e=1'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Rewatch S1 · E1'), findsOneWidget);
      expect(adapter.requests.where((r) => r.method != 'GET'), isEmpty);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({TargetPlatform.iOS}),
  );
}
