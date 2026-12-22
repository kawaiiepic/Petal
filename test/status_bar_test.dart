import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/pages/player/player_theme.dart';
import 'package:petal/theme/status_bar.dart';
import 'package:petal/widgets/overview/overview_hero.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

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
      const ShadcnApp(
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
