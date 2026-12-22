import 'package:petal/router/editable_cupertino_page.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/pages/settings_page.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('iPhone edge swipe keeps edits when discard is cancelled', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    BackendApi.authState.setLoggedIn({'id': 'viewer'});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('Settings home')),
        GoRoute(
          path: '/playback',
          onExit: SettingsPage.allowPlaybackExit,
          pageBuilder: (_, state) => EditableCupertinoPage(
            key: state.pageKey,
            child: const SettingsPage(category: SettingsCategory.playback),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ShadcnApp.router(
        localizationsDelegates: const [
          ios.DefaultCupertinoLocalizations.delegate,
        ],
        routerConfig: router,
      ),
    );
    await tester.pumpAndSettle();
    router.push<void>('/playback');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.plus));
    await tester.pumpAndSettle();
    Future<void> swipe() async {
      await tester.dragFrom(const Offset(2, 310), const Offset(330, 0));
      await tester.pumpAndSettle();
    }

    await swipe();
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Save').hitTestable(), findsOneWidget);
    await swipe();
    await tester.tap(find.text('Discard changes'));
    await tester.pumpAndSettle();
    expect(find.text('Settings home'), findsOneWidget);
    router.push<void>('/playback');
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsNothing);
    await swipe();
    expect(find.text('Settings home'), findsOneWidget);
    expect(find.text('Discard playback changes?'), findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: const TargetPlatformVariant({TargetPlatform.iOS}));
}
