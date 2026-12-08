import 'package:dio/dio.dart';
import 'package:petal/api/builtin_addons.dart';
import 'package:petal/api/home_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/pages/addons_page.dart';
import 'package:petal/widgets/addons/addon_tile.dart';
import 'package:petal/widgets/back_button.dart' as petal;
import 'package:petal/router/app_router.dart';
import 'package:petal/theme/app_theme.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sizer/sizer.dart';
import 'support/recording_adapter.dart';

void main() {
  testWidgets('Addons manages Home rows and optional widgets with compact controls', (tester) async {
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
    for (final name in ['Petal Catalog', ...BuiltinAddon.values.map((addon) => addon.label)]) {
      final logo = tester.widget<SvgPicture>(find.descendant(
        of: find.widgetWithText(AddonTile, name),
        matching: find.byType(SvgPicture),
      ));
      expect((logo.bytesLoader as SvgAssetLoader).assetName, 'assets/images/logo-clean.svg');
    }
    expect(await BuiltinAddon.transcript.enabled(), isFalse);
    expect(await BuiltinAddon.openSubtitles.enabled(), isFalse);
    await tester.tap(find.descendant(of: find.byType(AddonsPage), matching: find.byIcon(LucideIcons.slidersHorizontal)).first);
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
    expect(find.text('Browse'), findsNothing);
    expect(find.descendant(of: find.byType(AddonsPage), matching: find.byType(petal.BackButton)), findsNothing);
    final remove = find.byIcon(LucideIcons.trash2);
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await transition();
    expect(await BuiltinAddon.openSubtitles.enabled(), isFalse);
    expect(find.text('Install'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
  });
}
