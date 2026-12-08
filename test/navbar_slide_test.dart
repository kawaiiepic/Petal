import 'package:flutter_test/flutter_test.dart';
import 'package:sizer/sizer.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/navigation/navbar_slide.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

void main() {
  for (final screen in [ScreenType.mobile, ScreenType.desktop]) {
    testWidgets('${screen.name} tab entries slide on the expected axis', (
      tester,
    ) async {
      final desktop = screen == ScreenType.desktop;
      final router = GoRouter(
        routes: [
          for (final path in ['/', '/next'])
            GoRoute(
              path: path,
              pageBuilder: (_, state) =>
                  (state.extra as NavbarSlide? ?? NavbarSlide.none).page(
                    state,
                    Center(child: Text(path)),
                  ),
            ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        TvLayout(
          screenType: screen,
          child: ShadcnApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      final center = tester.getCenter(find.text('/'));
      for (final (path, slide) in [
        ('/next', NavbarSlide.fromRight),
        ('/', NavbarSlide.fromLeft),
      ]) {
        router.go(path, extra: slide);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 70));
        final delta = tester.getCenter(find.text(path)) - center;
        expect(
          (desktop ? delta.dy : delta.dx) * slide.direction,
          greaterThan(0),
        );
        expect(desktop ? delta.dx : delta.dy, closeTo(0, .01));
        await tester.pumpAndSettle();
        expect(tester.getCenter(find.text(path)), center);
      }
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      router.go('/next', extra: NavbarSlide.fromRight);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.getCenter(find.text('/next')), center);
      await tester.pumpAndSettle();
    });
  }
}
