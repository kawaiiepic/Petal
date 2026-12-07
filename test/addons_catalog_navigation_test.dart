import 'package:dio/dio.dart';
import 'package:petal/api/builtin_addons.dart';
import 'package:petal/api/home_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/pages/addons_page.dart';
import 'package:petal/pages/petal_catalog_page.dart';
import 'package:petal/router/app_router.dart';
import 'package:petal/theme/app_theme.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sizer/sizer.dart';
import 'support/recording_adapter.dart';

void main() {
  testWidgets('Addons opens the built-in catalog and Back returns to Addons', (tester) async {
    SharedPreferences.setMockInitialValues({});
    BackendApi.dio = Dio()..httpClientAdapter = (RecordingAdapter()
      ..respond = (_) => jsonBody({'result': [], 'results': [], 'total_pages': 0}));
    BackendApi.authState.setLoggedIn({'id': 'viewer'});
    BackendApi.authState.setInitializing(false);
    final router = AppRouter.appRouter;
    router.go('/search');
    await tester.pumpWidget(glass.LiquidGlassWidgets.wrap(
      theme: glass.GlassThemeData.simple(quality: glass.GlassQuality.minimal),
      child: Sizer(maxTabletWidth: tvTabletBreakpoint, builder: (_, _, screen) =>
        TvLayout(screenType: screen, child: ShadcnApp.router(routerConfig: router,
          theme: ThemeData(colorScheme: AppTheme.desktopDarkScheme)))),
    ));
    Future<void> transition() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
    }

    router.push('/addons');
    await transition();
    expect(find.text('Install'), findsNWidgets(2));
    expect(await BuiltinAddon.transcript.enabled(), isFalse);
    expect(await BuiltinAddon.openSubtitles.enabled(), isFalse);
    await tester.tap(find.text('Features').first);
    await transition();
    await tester.ensureVisible(find.text('Trending TV'));
    await tester.tap(find.text('Trending TV'));
    await transition();
    expect(HomeLayout.instance.hidden, contains('catalogTrendingTv'));
    final install = find.text('Install').first;
    await tester.ensureVisible(install);
    await tester.tap(install);
    await transition();
    expect(await BuiltinAddon.openSubtitles.enabled(), isTrue);
    expect(find.text('Install'), findsOneWidget);
    final catalog = find.text('Browse');
    await tester.ensureVisible(catalog);
    await tester.tap(catalog);
    await transition();
    expect(find.byType(PetalCatalogPage), findsOneWidget);
    expect(find.text('Movies'), findsWidgets);
    expect(tester.takeException(), isNull);
    router.pop();
    await transition();
    expect(find.byType(AddonsPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
  });
}
