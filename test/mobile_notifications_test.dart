import 'package:dio/dio.dart';
import 'package:flutter/material.dart' show DefaultMaterialLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' show GlassContainer;
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/navigation/notifications_button.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets(
    'Mobile bell opens a dismissible bottom sheet without a close button',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final auth = BackendApi.authState;
      auth.setLoggedIn({'id': 'account'});
      auth.setProfile(
        Profile(id: 'viewer', userId: 'account', name: 'Viewer', createdAt: ''),
      );
      var followed = false;
      final dio = BackendApi.dio = Dio()
        ..httpClientAdapter = (RecordingAdapter()
          ..respond = (request) {
            if (request.path.endsWith('/versions'))
              return jsonBody({}, status: 404);
            if (request.path.endsWith('/social/follows/jordan')) {
              expect(request.method, 'PUT');
              followed = true;
              return jsonBody({});
            }
            if (request.path.endsWith('/social/profiles/jordan')) {
              return jsonBody({
                'result': {
                  'id': 'jordan',
                  'name': 'Jordan',
                  'following': followed,
                },
              });
            }
            return jsonBody({
              'result': [
                if (request.path.endsWith('/social/notifications/viewer'))
                  {
                    'id': 1,
                    'kind': 'new_follower',
                    'other_profile_id': 'jordan',
                    'other_profile_name': 'Jordan',
                    'created_at': 3000,
                  },
              ],
            });
          });
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Align(
              alignment: Alignment.topRight,
              child: NotificationsButton(),
            ),
          ),
        ],
      );
      addTearDown(() {
        router.dispose();
        dio.close();
        auth.setLoggedIn(null);
      });
      await tester.pumpWidget(
        ShadcnApp.router(
          routerConfig: router,
          localizationsDelegates: const [DefaultMaterialLocalizations.delegate],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(NotificationsButton));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/');
      expect(find.byType(GlassContainer), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Notifications')).dy,
        greaterThan(300),
      );
      expect(find.text('Releases'), findsNothing);
      expect(find.text('Followers'), findsNothing);
      expect(find.textContaining('View all'), findsNothing);
      expect(find.byTooltip('Close'), findsNothing);
      expect(find.byIcon(LucideIcons.x), findsNothing);
      expect(find.text('New'), findsOneWidget);
      await tester.tap(find.text('Follow back'));
      await tester.pumpAndSettle();
      expect(followed, isTrue);
      expect(find.text('Earlier'), findsOneWidget);
      expect(find.text('New'), findsNothing);
      await tester.drag(find.text('Notifications'), const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(find.text('Notifications'), findsNothing);
      await tester.tap(find.byType(NotificationsButton));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 80));
      await tester.pumpAndSettle();
      expect(find.text('Mark all as read'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
