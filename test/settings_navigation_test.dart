import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart'
    show CupertinoNavigationBarBackButton, DefaultCupertinoLocalizations;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/navigation/desktop_notifications.dart';
import 'package:petal/navigation/desktop_tv_shell.dart';
import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/router/app_router.dart';
import 'package:petal/theme/app_theme.dart';
import 'package:petal/widgets/back_button.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sizer/sizer.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets('Settings and its categories stay inside the navigation shell', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Petal',
      packageName: 'dev.blossomvale.petal',
      version: '1.0',
      buildNumber: '1',
      buildSignature: '',
    );
    final dio = BackendApi.dio = Dio()
      ..httpClientAdapter = (RecordingAdapter()
        ..respond = (request) {
          if (request.uri.host == 'api.github.com') {
            return request.uri.path.endsWith('/contributors')
                ? jsonBody([])
                : jsonBody({'sha': '0123456789abcdef'});
          }
          return jsonBody({'result': []});
        });
    BackendApi.authState.setLoggedIn({'id': 'viewer'});
    BackendApi.authState.setInitializing(false);
    final router = AppRouter.appRouter;
    router.go('/settings');
    addTearDown(() {
      router.dispose();
      BackendApi.authState.setLoggedIn(null);
      dio.close();
    });
    await tester.pumpWidget(
      glass.LiquidGlassWidgets.wrap(
        theme: glass.GlassThemeData.simple(quality: glass.GlassQuality.minimal),
        child: Sizer(
          maxTabletWidth: tvTabletBreakpoint,
          builder: (_, _, screen) => TvLayout(
            screenType: screen,
            child: ShadcnApp.router(
              localizationsDelegates: const [DefaultCupertinoLocalizations.delegate],
              routerConfig: router,
              themeMode: ThemeMode.dark,
              darkTheme: ThemeData(colorScheme: AppTheme.desktopDarkScheme),
            ),
          ),
        ),
      ),
    );
    Future<void> draw() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
    }

    final dock = find.byType(IosNavigationDock);
    final search = find.descendant(of: dock, matching: find.text('Search'));
    await draw();
    expect(find.text('Settings & About').hitTestable(), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    expect(search.hitTestable(), findsOneWidget);
    expect(find.text('Administration'), findsNothing);
    router.go('/settings/admin');
    await draw();
    expect(router.state.uri.path, '/settings');
    await tester.ensureVisible(find.text('Playback'));
    await tester.tap(find.text('Playback'));
    await draw();
    expect(router.state.uri.path, '/settings/playback');
    expect(find.byType(BackButton).hitTestable(), findsOneWidget);
    await tester.tap(find.text('Disabled').first);
    await draw();
    await tester.tap(find.text('Outplayer').last);
    await draw();
    expect((await SharedPreferences.getInstance()).getString('external_player'), 'Outplayer');
    expect(search.hitTestable(), findsOneWidget);
    router.pop();
    await draw();
    expect(find.text('Settings & About').hitTestable(), findsOneWidget);
    await tester.tap(search);
    await draw();
    expect(router.state.uri.path, '/search');

    tester.view.physicalSize = const Size(1280, 800);
    router.push<void>('/settings');
    await draw();
    expect(find.byType(DesktopTvShell), findsOneWidget);
    expect(find.text('Settings & About').hitTestable(), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);

    router.push<void>('/friends');
    await draw();
    expect(router.canPop(), isTrue);
    expect(find.text('Friends').hitTestable(), findsOneWidget);
    expect(find.byType(CupertinoNavigationBarBackButton), findsNothing);

    await tester.tap(find.text('Account').hitTestable());
    await draw();
    await tester.tap(find.text('Notifications').hitTestable());
    await draw();
    expect(router.state.uri.path, '/notifications');
    expect(find.byType(DesktopTvShell), findsOneWidget);
    expect(find.text('Friends'), findsOneWidget);
    expect(find.text('Select a profile to see notifications.'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await draw();
    expect(router.state.uri.path, '/friends');

    final bell = find.byType(DesktopNotifications);
    expect(tester.getCenter(bell).dx, greaterThan(1200));
    await tester.tap(bell);
    await draw();
    expect(router.state.uri.path, '/friends');
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Mark all as read'), findsOneWidget);
    expect(find.text('Releases'), findsNothing);
    expect(find.text('Followers'), findsNothing);
    expect(find.textContaining('View all'), findsNothing);
    await tester.tapAt(const Offset(16, 16));
    await draw();
    expect(router.state.uri.path, '/friends');
    expect(find.text('Mark all as read'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));
}
