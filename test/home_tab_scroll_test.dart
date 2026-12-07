import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/navigation/app_navigation.dart';
import 'package:petal/navigation/home_feed_scroll.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

void main() {
  testWidgets(
    'tapping the active Home dock tab scrolls its routed feed to the beginning',
    (tester) async {
      late ScrollController feed;
      final router = GoRouter(
        routes: [
          ShellRoute(
            builder: (_, state, child) =>
                AppNavigation(state: state, child: child),
            routes: [
              GoRoute(
                path: '/',
                builder: (context, _) {
                  feed = HomeFeedScroll.maybeOf(context)!;
                  return ListView.builder(
                    controller: feed,
                    itemExtent: 100,
                    itemCount: 80,
                    itemBuilder: (_, i) => Text('Row $i'),
                  );
                },
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        glass.LiquidGlassWidgets.wrap(
          theme: glass.GlassThemeData.simple(
            quality: glass.GlassQuality.minimal,
          ),
          child: TvLayout(
            screenType: ScreenType.mobile,
            child: ShadcnApp.router(routerConfig: router),
          ),
        ),
      );
      await tester.pumpAndSettle();
      feed.jumpTo(3000);
      await tester.pump();
      await tester.tap(find.text('Home').hitTestable());
      await tester.pumpAndSettle();
      expect(feed.offset, 0);
      expect(find.text('Row 0'), findsOneWidget);
    },
  );
}
