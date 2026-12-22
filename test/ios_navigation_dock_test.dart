import 'package:petal/api/retained_player.dart';
import 'package:petal/models/playback_item.dart';
import 'package:petal/models/stream_item.dart';
import 'package:petal/navigation/retained_player_button.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/theme/app_theme.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

void main() {
  test(
    'dock clearance counts the safe area once and responds to the mini player',
    () {
      expect(
        DockClearance.calculate(
          visible: false,
          safeBottom: 34,
          miniExpanded: true,
        ),
        0,
      );
      expect(
        DockClearance.calculate(
          visible: true,
          safeBottom: 34,
          miniExpanded: false,
        ),
        110,
      );
      expect(
        DockClearance.calculate(
          visible: true,
          safeBottom: 34,
          miniExpanded: true,
        ),
        170,
      );
    },
  );

  testWidgets(
    'large accessibility text keeps all five tabs reachable at phone widths',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final width in [320.0, 390.0, 430.0]) {
        tester.view.physicalSize = Size(width, 700);
        final pressed = <DockDestination>[];
        await tester.pumpWidget(
          glass.LiquidGlassWidgets.wrap(
            theme: glass.GlassThemeData.simple(
              quality: glass.GlassQuality.minimal,
            ),
            child: ShadcnApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 700),
                  textScaler: const TextScaler.linear(2.5),
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: IosNavigationDock(
                      selectedDestination: DockDestination.downloads,
                      onSelected: pressed.add,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final bar = tester.getRect(find.byType(IosNavigationDock));
        expect(bar.height, lessThanOrEqualTo(IosNavigationDock.clearance));
        for (final destination in DockDestination.values) {
          final label = find.text(destination.label).hitTestable();
          expect(label, findsOneWidget);
          expect(bar.contains(tester.getCenter(label)), isTrue);
          expect(find.bySemanticsLabel(destination.label), findsWidgets);
          await tester.tap(label);
        }
        expect(pressed, DockDestination.values);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'offline mini player fits the reserved space with accessibility text',
    (tester) async {
      final source = StreamItem.localFile(
        path: '/offline/movie.mp4',
        title: 'Long offline movie title',
      );
      final media = RetainedMedia(
        source: source,
        item: PlaybackItem(mediaId: 41, stream: source),
        position: const Duration(minutes: 30),
        duration: const Duration(hours: 2),
      );
      for (final collapsed in [false, true]) {
        await tester.pumpWidget(
          glass.LiquidGlassWidgets.wrap(
            theme: glass.GlassThemeData.simple(
              quality: glass.GlassQuality.minimal,
            ),
            child: ShadcnApp(
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(2.5)),
                child: Center(
                  child: SizedBox(
                    width: collapsed ? 164 : 288,
                    child: RetainedPlayerButton(
                      media: media,
                      mobile: true,
                      collapsed: collapsed,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(source.title), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp('Long offline movie title')),
          findsOneWidget,
        );
        expect(
          tester.getSize(find.byType(RetainedPlayerButton)).height + 6,
          lessThanOrEqualTo(IosNavigationDock.miniPlayerClearance),
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('iOS dock fits a compact phone and exposes all destinations', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final pressed = <String>[];

    await tester.pumpWidget(
      glass.LiquidGlassWidgets.wrap(
        theme: glass.GlassThemeData.simple(quality: glass.GlassQuality.minimal),
        child: ShadcnApp(
          themeMode: ThemeMode.dark,
          darkTheme: ThemeData(colorScheme: AppTheme.darkScheme),
          home: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: IosNavigationDock(
                selectedDestination: DockDestination.history,
                onSelected: (destination) => pressed.add(destination.label),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    const destinations = [
      'Home',
      'Collection',
      'History',
      'Downloads',
      'Search',
    ];
    for (final label in destinations) {
      final item = find.text(label).hitTestable();
      expect(item, findsOneWidget);
      await tester.tap(item);
    }
    expect(pressed, destinations);
    expect(
      tester
          .widget<glass.GlassTabBar>(find.byType(glass.GlassTabBar))
          .selectedIconColor,
      AppTheme.darkScheme.primary,
    );
    expect(
      tester
          .widget<glass.GlassTabBar>(find.byType(glass.GlassTabBar))
          .selectedIndex,
      2,
    );
    expect(tester.takeException(), isNull);
  });
}
