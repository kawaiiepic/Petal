import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/api/home_layout.dart';
import 'package:petal/navigation/home_feed_scroll.dart';
import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/pages/dashboard/search_results_page.dart';
import 'package:petal/pages/home_page.dart';
import 'package:petal/router/app_router.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sizer/sizer.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets('Home remains usable when leaving Search mid-transition', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'home.layout': jsonEncode({
        'orderVersion': 1,
        'order': [],
        'hidden': HomeLayout.labels.keys.toList(),
      }),
    });
    await tester.runAsync(DownloadManager.load);
    await HomeLayout.instance.load();
    var discoveryRequests = 0;
    final dio = BackendApi.dio = Dio()
      ..httpClientAdapter = (RecordingAdapter()
        ..respond = (request) {
          if (request.queryParameters['url'] == '/genre/tv/list') {
            discoveryRequests++;
            return jsonBody({'genres': []});
          }
          return jsonBody({'result': [], 'results': []});
        });
    final auth = BackendApi.authState;
    auth.setLoggedIn({'id': 'tab-switch-test'});
    auth.setInitializing(false);
    final router = AppRouter.appRouter;
    addTearDown(() {
      router.dispose();
      auth.setLoggedIn(null);
      dio.close();
    });
    await tester.pumpWidget(
      glass.LiquidGlassWidgets.wrap(
        theme: glass.GlassThemeData.simple(quality: glass.GlassQuality.minimal),
        child: Sizer(
          builder: (_, _, screen) => TvLayout(
            screenType: screen,
            child: ShadcnApp.router(routerConfig: router),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    Finder tab(String label) => find
        .descendant(
          of: find.byType(IosNavigationDock),
          matching: find.text(label),
        )
        .hitTestable();
    final navigator = find.byKey(
      router.configuration.routes.whereType<ShellRoute>().single.navigatorKey,
    );
    final shell = tester.state<NavigatorState>(navigator);

    for (var i = 0; i < 3; i++) {
      await tester.tap(tab('Search'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(router.state.uri.path, '/search');
      expect(find.byType(SearchResultsPage), findsOneWidget);
      expect(tester.state<NavigatorState>(navigator), same(shell));
      expect(
        find.ancestor(of: navigator, matching: find.byType(HomeFeedScroll)),
        findsOneWidget,
      );

      await tester.tap(tab('Home'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(router.state.uri.path, '/');
      expect(find.byType(HomePage).hitTestable(), findsOneWidget);
      expect(find.byType(SearchResultsPage), findsNothing);
      expect(tester.state<NavigatorState>(navigator), same(shell));
      expect(tester.takeException(), isNull);
    }

    expect(discoveryRequests, 0);
    expect(find.text('Featured titles are unavailable'), findsOneWidget);
    expect(find.bySemanticsLabel('Account'), findsOneWidget);
    await tester.tap(tab('Search'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(discoveryRequests, 1);

    final input = find.byType(EditableText);
    await tester.enterText(input, 'Eleanor');
    final focus = tester.widget<EditableText>(input).focusNode;
    tester.view.viewInsets = const FakeViewPadding(bottom: 330);
    await tester.pump();
    expect(find.byType(IosNavigationDock), findsNothing);
    expect(focus.hasFocus, isTrue);
    expect(find.bySemanticsLabel('Search filters').hitTestable(), findsOneWidget);
    expect(tester.widget<EditableText>(input).controller.text, 'Eleanor');
    tester.view.resetViewInsets();
    await tester.pump();
    expect(tab('Search'), findsOneWidget);
    expect(tester.widget<EditableText>(input).focusNode, same(focus));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
  }, variant: const TargetPlatformVariant({TargetPlatform.iOS}));
}
