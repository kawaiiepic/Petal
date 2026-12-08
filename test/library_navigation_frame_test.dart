import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/navigation/compact_page_title.dart';
import 'package:petal/navigation/desktop_tv_shell.dart';
import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/router/app_router.dart';
import 'package:petal/pages/downloads_page.dart';
import 'package:petal/widgets/back_button.dart';
import 'package:petal/widgets/library/library_page_frame.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets(
    'library and add-ons share the navigation shell and compact title',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(DownloadManager.load);
      BackendApi.dio = Dio()..httpClientAdapter = RecordingAdapter();
      BackendApi.authState.setLoggedIn({'id': 'reader'});
      BackendApi.authState.setInitializing(false);
      final router = AppRouter.appRouter..go('/addons');
      addTearDown(() {
        router.dispose();
        BackendApi.authState.setLoggedIn(null);
      });
      await tester.pumpWidget(
        glass.LiquidGlassWidgets.wrap(
          theme: glass.GlassThemeData.simple(
            quality: glass.GlassQuality.minimal,
          ),
          child: Sizer(
            maxTabletWidth: tvTabletBreakpoint,
            builder: (_, _, screen) => TvLayout(
              screenType: screen,
              child: ShadcnApp.router(routerConfig: router),
            ),
          ),
        ),
      );
      Future<void> draw() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
      }

      for (final (path, title) in [
        ('/addons', 'Add-ons'),
        ('/collection', 'Collection'),
        ('/history', 'Playback history'),
        ('/downloads', 'Downloads'),
      ]) {
        router.go(path);
        await draw();
        expect(find.byType(IosNavigationDock), findsOneWidget);
        expect(find.byType(BackButton), findsNothing);
        expect(router.canPop(), isFalse);
        final heading = find.byWidgetPredicate(
          (widget) => widget is CompactPageTitle && widget.title == title,
        );
        expect(heading, findsOneWidget);
        expect(
          find.descendant(
            of: heading,
            matching: find.bySemanticsLabel('Account'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(LibraryPageFrame),
            matching: find.byType(Scaffold),
          ),
          findsNothing,
        );
      }

      tester.view.physicalSize = const Size(1280, 800);
      router.go('/addons');
      await draw();
      expect(find.byType(DesktopTvShell), findsOneWidget);
      expect(find.text('Add-ons'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);

      await tester.tap(find.text('Search'));
      await draw();
      await tester.tap(find.text('Downloads'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      final downloads = find.byType(DownloadsPage);
      final shell = tester.getTopLeft(find.byType(DesktopTvShell));
      final moving = tester.getTopLeft(downloads);
      expect(moving.dy, greaterThan(shell.dy));
      await draw();
      final settled = tester.getTopLeft(downloads);
      expect(settled.dx, closeTo(moving.dx, .01));
      expect(settled.dy, closeTo(shell.dy, .01));
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({TargetPlatform.linux}),
  );
}
