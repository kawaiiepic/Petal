import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' show GlassContainer;
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/navigation/desktop_notifications.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart' show ShadcnApp;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets(
    'Desktop notifications scroll in the popover without filters or a footer',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final auth = BackendApi.authState;
      auth.setLoggedIn({'id': 'desktop-account'});
      auth.setProfile(
        Profile(
          id: 'desktop-viewer',
          userId: 'desktop-account',
          name: 'Viewer',
          createdAt: '',
        ),
      );
      final dio = BackendApi.dio = Dio();
      dio.httpClientAdapter = (RecordingAdapter()
        ..respond = (request) {
          if (request.path.endsWith('/versions'))
            return jsonBody({}, status: 404);
          return jsonBody({
            'result': [
              if (request.path.endsWith(
                '/social/notifications/desktop-viewer',
              )) ...[
                {
                  'id': 12,
                  'kind': 'new_follower',
                  'other_profile_name': 'Jordan',
                  'created_at': 3000,
                },
                for (var i = 0; i < 20; i++)
                  {
                    'id': 100 + i,
                    'kind': 'new_follower',
                    'other_profile_name': 'Viewer $i',
                    'created_at': 2000 - i,
                  },
              ],
            ],
          });
        });
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Center(child: DesktopNotifications()),
          ),
        ],
      );
      addTearDown(() {
        router.dispose();
        auth.setLoggedIn(null);
        dio.close();
      });
      await tester.pumpWidget(ShadcnApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(find.text('21'), findsOneWidget);
      await tester.tap(find.byType(DesktopNotifications));
      await tester.pumpAndSettle();
      expect(
        find.text('Jordan started following you').hitTestable(),
        findsOneWidget,
      );
      expect(find.byType(GlassContainer), findsOneWidget);
      expect(find.text('Releases'), findsNothing);
      expect(find.text('Followers'), findsNothing);
      expect(find.textContaining('View all'), findsNothing);
      final last = find.text('Viewer 19 started following you');
      expect(last.hitTestable(), findsNothing);
      await tester.scrollUntilVisible(last, 250);
      expect(last.hitTestable(), findsOneWidget);
      await tester.tap(find.text('Mark all as read'));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getStringList(
          'desktopNotificationsRead:${BackendApi.profileCacheKey}',
        ),
        ['activity:12', for (var i = 0; i < 20; i++) 'activity:${100 + i}'],
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('21'), findsNothing);
      expect(router.state.uri.path, '/');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
