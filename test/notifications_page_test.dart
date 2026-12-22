import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/pages/friends_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets(
    'Notifications shows releases, watchlist, follows, and invites for the active profile',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(600, 1100);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final auth = BackendApi.authState;
      auth.setLoggedIn({'id': 'account'});
      auth.setProfile(
        Profile(id: 'viewer', userId: 'account', name: 'Viewer', createdAt: ''),
      );
      addTearDown(() => auth.setLoggedIn(null));
      var dismissed = false;
      final dio = BackendApi.dio = Dio();
      dio.httpClientAdapter = (RecordingAdapter()
        ..respond = (request) {
          if (request.method == 'DELETE') {
            expect(
              request.uri.path,
              '/watch-parties/friends/viewer/inbox/AAAAAAAAAAAA',
            );
            dismissed = true;
            return jsonBody({});
          }
          if (request.path.endsWith('/social/notifications/viewer')) {
            return jsonBody({
              'result': [
                {
                  'id': 3,
                  'kind': 'new_follower',
                  'other_profile_id': 'f',
                  'other_profile_name': 'Blake',
                  'created_at': 3000,
                },
                {
                  'id': 2,
                  'kind': 'following',
                  'other_profile_id': 'a',
                  'other_profile_name': 'Avery',
                  'created_at': 2000,
                },
                {
                  'id': 1,
                  'kind': 'watchlist_added',
                  'tmdb_id': 42,
                  'media_type': 'movie',
                  'created_at': 1000,
                },
              ],
            });
          }
          if (request.path.endsWith('/track/library/viewer')) {
            return jsonBody({
              'result': [
                {'tmdb_id': 43, 'media_type': 'movie', 'watchlisted': true},
              ],
            });
          }
          if (request.path.endsWith('/tmdb/proxy')) {
            final movieId =
                (request.queryParameters['url'] as String).contains('/movie/43')
                ? 43
                : 42;
            return jsonBody({
              'id': movieId,
              'title': movieId == 43 ? 'Out Today' : 'Saved Movie',
              'release_date': DateTime.now().toIso8601String().split('T').first,
            });
          }
          if (request.path.endsWith('/versions'))
            return jsonBody({}, status: 404);
          if (!request.path.contains('/watch-parties/'))
            return jsonBody({'result': []});
          if (request.uri.path == '/watch-parties/AAAAAAAAAAAA') {
            return jsonBody({}, status: 503);
          }
          expect(request.uri.path, '/watch-parties/friends/viewer/list');
          return jsonBody({
            'friends': [
              {'id': 'friend', 'name': 'Friend'},
            ],
            'invitations': [
              if (!dismissed) {'code': 'AAAAAAAAAAAA', 'name': 'Alex'},
            ],
          });
        });
      final router = GoRouter(
        initialLocation: '/notifications',
        routes: [
          GoRoute(
            path: '/notifications',
            builder: (_, _) => const FriendsPage(notificationsOnly: true),
          ),
          GoRoute(
            path: '/settings/appearance',
            builder: (_, _) => const Text('General settings'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(CupertinoApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(find.text('Alex'), findsOneWidget);
      expect(find.text('Invited you to a watch party'), findsOneWidget);
      expect(find.text('Join'), findsOneWidget);
      expect(find.text('Following'), findsNothing);
      expect(find.text('Blake followed you'), findsOneWidget);
      expect(find.text('You followed Avery'), findsOneWidget);
      expect(find.text('Saved Movie'), findsOneWidget);
      expect(find.text('Out Today'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Dismiss invitation'));
      await tester.pumpAndSettle();
      expect(dismissed, isTrue);
      expect(find.text('No new watch-party invitations.'), findsOneWidget);

      await tester.tap(find.text('Release notification settings'));
      await tester.pumpAndSettle();
      expect(find.text('General settings'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
