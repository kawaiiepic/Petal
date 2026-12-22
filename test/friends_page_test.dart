import 'package:shared_preferences/shared_preferences.dart';
import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/pages/friends_page.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets(
    'invite a followed friend and open an incoming party without entering a code',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      BackendApi.authState.setProfile(
        Profile(id: 'me', userId: 'u', name: 'Me', createdAt: ''),
      );
      SharedPreferences.setMockInitialValues({});
      var roomReads = 0;
      bool invited = false, dismissed = false;
      BackendApi.dio = Dio()
        ..httpClientAdapter = (RecordingAdapter()
          ..respond = (request) {
            final path = request.uri.path;
            if (request.method == 'PUT' &&
                path == '/watch-parties/friends/me/invite/AAAAAAAAAAAA/f') {
              invited = true;
              return jsonBody({});
            }
            if (request.method == 'DELETE' &&
                path == '/watch-parties/friends/me/inbox/BBBBBBBBBBBB') {
              dismissed = true;
              return jsonBody({});
            }
            if (path == '/watch-parties/BBBBBBBBBBBB') {
              roomReads++;
              return jsonBody({'media': 42, 'season': 2, 'episode': 3});
            }
            if (path == '/tmdb/proxy') {
              return jsonBody({'id': 42, 'name': 'Midnight Harbor'});
            }
            expect(path, '/watch-parties/friends/me/list');
            return jsonBody({
              'friends': [
                {
                  'id': 'f',
                  'name': 'Alexander Delacroix-Williams',
                  'invited': invited ? 1 : 0,
                },
              ],
              'invitations': [
                if (!dismissed)
                  {'code': 'BBBBBBBBBBBB', 'name': 'Charlotte Alexandra Diaz'},
              ],
              'hosting': 'AAAAAAAAAAAA',
            });
          });
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const FriendsPage()),
          GoRoute(
            path: '/player',
            builder: (_, state) => Text(state.uri.toString()),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(CupertinoApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(find.text('Midnight Harbor · S2 E3'), findsOneWidget);
      await tester.tap(find.text('Invite'));
      await tester.pumpAndSettle();
      expect(find.text('Invited'), findsOneWidget);
      expect(roomReads, 1);
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();
      expect(
        find.text('/player?party=BBBBBBBBBBBB&media=42&s=2&e=3'),
        findsOneWidget,
      );
      expect(dismissed, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
