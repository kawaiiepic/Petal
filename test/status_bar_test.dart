import 'package:flutter/cupertino.dart'
    show CupertinoPage, CupertinoApp, CupertinoThemeData;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/pages/friends_page.dart';
import 'package:petal/pages/player/player_theme.dart';
import 'package:petal/router/popup_page.dart';
import 'package:petal/theme/status_bar.dart';
import 'package:petal/widgets/profile/notification_glass_surface.dart';
import 'package:petal/widgets/overview/overview_hero.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

void main() {
  SystemUiOverlayStyle? style(WidgetTester tester) => tester
      .binding
      .renderViews
      .first
      .debugLayer!
      .find<SystemUiOverlayStyle>(const Offset(200, 20));

  testWidgets('clock contrast follows the title art as it scrolls away', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 844);
    tester.view.padding = const FakeViewPadding(top: 54);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const TvLayout(
        screenType: ScreenType.mobile,
        child: ShadcnApp(
          home: PetalStatusBar(
            brightness: Brightness.light,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  OverviewHero(
                    type: MediaType.movie,
                    id: null,
                    title: 'Petal',
                    actions: SizedBox.shrink(),
                  ),
                  SizedBox(height: 1400),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(style(tester)?.statusBarBrightness, Brightness.dark);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    expect(style(tester)?.statusBarBrightness, Brightness.light);
    expect(style(tester)?.statusBarIconBrightness, Brightness.dark);
  });

  testWidgets(
    'a glass sheet preserves clock contrast over its dimmed backdrop',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 844);
      tester.view.padding = const FakeViewPadding(top: 54);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ShadcnApp(
          home: PetalStatusBar(
            brightness: Brightness.light,
            child: Navigator(
              pages: [
                const CupertinoPage<void>(child: SizedBox.expand()),
                PopupPage(
                  key: const ValueKey('notice'),
                  title: 'Notifications',
                  surfaceBuilder: (child) =>
                      NotificationGlassSurface(radius: 22, child: child),
                  child: const SizedBox.expand(),
                ),
              ],
              onDidRemovePage: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Notifications'), findsOneWidget);
      expect(style(tester)?.statusBarBrightness, Brightness.dark);
    },
  );

  testWidgets(
    'transparent Friends header uses Petal appearance for clock contrast',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 844);
      tester.view.padding = const FakeViewPadding(top: 54);
      addTearDown(tester.view.reset);
      for (final brightness in [Brightness.light, Brightness.dark]) {
        await tester.pumpWidget(
          CupertinoApp(
            theme: CupertinoThemeData(brightness: brightness),
            home: const FriendsPage(),
          ),
        );
        await tester.pumpAndSettle();
        expect(style(tester)?.statusBarBrightness, brightness);
      }
    },
  );

  testWidgets('video uses light icons even over a light page', (tester) async {
    await tester.pumpWidget(
      const ShadcnApp(
        home: PetalStatusBar(
          brightness: Brightness.light,
          child: PlayerTheme(child: SizedBox.expand()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(style(tester)?.statusBarBrightness, Brightness.dark);
    expect(style(tester)?.statusBarIconBrightness, Brightness.light);
  });
}
