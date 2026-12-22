import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/pages/admin_page.dart';
import 'package:petal/pages/admin_profile_activity_page.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/recording_adapter.dart';

Widget app(Widget child) => glass.LiquidGlassWidgets.wrap(
  theme: glass.GlassThemeData.simple(quality: glass.GlassQuality.minimal),
  child: ShadcnApp(
    localizationsDelegates: const [ios.DefaultCupertinoLocalizations.delegate],
    home: child,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  BackendApi.dio = Dio();
  late RecordingAdapter adapter;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BackendApi.authState.setLoggedIn({'id': 'me', 'is_admin': true});
    adapter = RecordingAdapter();
    BackendApi.dio.httpClientAdapter = adapter;
  });

  testWidgets(
    'moderation requires a reason and cannot target another administrator',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      adapter.respond = (request) => jsonBody({
        'success': true,
        'total': 2,
        'items': [
          {'id': 'other', 'username': 'Admin user', 'is_admin': true},
          {
            'id': 'a',
            'username': 'Alexander Delacroix-Williams',
            'email': 'alexander.delacroix-williams@example.org',
            'profile_count': 2,
          },
        ],
      });
      await tester.pumpWidget(app(const AdminPage()));
      await tester.pumpAndSettle();
      expect(find.text('Suspend account'), findsNothing);
      await tester.tap(find.text('Admin user'));
      await tester.pumpAndSettle();
      expect(find.text('Protected administrator account'), findsOneWidget);
      expect(find.text('Suspend account'), findsNothing);
      await tester.tap(find.text('Admin user'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alexander Delacroix-Williams'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Suspend account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suspend account'));
      await tester.pumpAndSettle();
      final confirm = find.widgetWithText(
        PetalButton,
        'Confirm · Suspend account',
      );
      expect(tester.widget<PetalButton>(confirm).onPressed, isNull);
      await tester.enterText(find.byType(EditableText).last, 'Review pending');
      await tester.pumpAndSettle();
      expect(tester.widget<PetalButton>(confirm).onPressed, isNotNull);
      await tester.ensureVisible(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(confirm, findsNothing);
      expect(adapter.requests.where((r) => r.method != 'GET'), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'account changes ignore stale profile responses and clear records when access ends',
    (tester) async {
      final pending = Completer<ResponseBody>();
      adapter.respond = (request) {
        if (request.uri.path.endsWith('/old/profiles')) return pending.future;
        if (request.uri.path.endsWith('/activity'))
          return jsonBody({
            'success': true,
            'items': [
              {
                'media_type': 'episode',
                'title': 'Midnight Harbor',
                'completion': .62,
                'watches': [1700000000, 1699999000],
              },
            ],
          });
        return jsonBody({
          'success': true,
          'items': [
            {'name': 'New profile', 'id': 'new'},
          ],
        });
      };
      await tester.pumpWidget(
        app(const AdminProfileActivityPage(userId: 'old')),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(adapter.count('/old/profiles'), 1);
      await tester.pumpWidget(
        app(const AdminProfileActivityPage(userId: 'new', accountName: 'Alex')),
      );
      await tester.pumpAndSettle();
      pending.complete(
        jsonBody({
          'success': true,
          'items': [
            {'name': 'Old profile', 'id': 'old'},
          ],
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('Old profile'), findsNothing);
      expect(find.text('Alex'), findsOneWidget);
      await tester.tap(find.text('New profile'));
      await tester.pumpAndSettle();
      expect(find.text('Midnight Harbor'), findsOneWidget);
      expect(find.text('62%'), findsOneWidget);
      expect(find.text('Alex'), findsOneWidget);
      expect(find.textContaining('null'), findsNothing);
      await tester.tap(find.text('View watch dates (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Hide watch dates'), findsOneWidget);
      BackendApi.authState.setLoggedIn({'id': 'another', 'is_admin': true});
      await tester.pumpAndSettle();
      expect(find.text('Administrator access required'), findsOneWidget);
      expect(find.text('Midnight Harbor'), findsNothing);
      expect(find.text('New profile'), findsNothing);
      expect(find.text('Alex'), findsNothing);
    },
  );
}
