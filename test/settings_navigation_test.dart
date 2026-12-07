import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/navigation/desktop_tv_shell.dart';
import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/router/app_router.dart';
import 'package:petal/theme/app_theme.dart';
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
    expect(search.hitTestable(), findsOneWidget);
    expect(find.text('Administration'), findsNothing);
    router.go('/settings/admin');
    await draw();
    expect(router.state.uri.path, '/settings');
    await tester.ensureVisible(find.text('Playback'));
    await tester.tap(find.text('Playback'));
    await draw();
    expect(router.state.uri.path, '/settings/playback');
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
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));
}
