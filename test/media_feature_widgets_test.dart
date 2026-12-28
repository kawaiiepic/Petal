import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/pages/player/overlay/playback_recovery_overlay.dart';
import 'package:petal/pages/home_customization_page.dart';
import 'package:petal/api/home_layout.dart';
import 'package:petal/models/stream_item.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

Widget app(Widget child) => ShadcnApp(home: Scaffold(child: child));
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  testWidgets(
    'recovery exposes retry, source alternatives, and local-only recovery',
    (tester) async {
      var retries = 0, sources = 0, closes = 0;
      StreamItem? selected;
      final source = StreamItem.localFile(
        path: '/tmp/source.mp4',
        title: 'Alternative',
      );
      Widget recovery(bool offline) => app(
        PlaybackRecoveryOverlay(
          retry: () => retries++,
          findSources: () => sources++,
          close: () => closes++,
          choose: (value) => selected = value,
          offline: offline,
          loading: false,
          sources: offline ? null : [source],
        ),
      );
      await tester.pumpWidget(recovery(false));
      await tester.tap(find.text('Retry source'));
      await tester.pump();
      expect(retries, 1);
      await tester.tap(find.text('Choose another source'));
      await tester.pump();
      expect(sources, 1);
      await tester.tap(find.textContaining('Alternative'));
      await tester.pump();
      expect(selected, source);
      await tester.pumpWidget(recovery(true));
      expect(find.text('Choose another source'), findsNothing);
      await tester.tap(find.text('Close player'));
      await tester.pump();
      expect(closes, 1);
    },
  );
  testWidgets(
    'Home editor hides and reorders sections without removing the editor',
    (tester) async {
      await HomeLayout.instance.load();
      await HomeLayout.instance.reset();
      await tester.pumpWidget(app(const HomeCustomizationPage()));
      await tester.pumpAndSettle();
      final row = find
          .ancestor(of: find.text('Continue Watching'), matching: find.byType(Row))
          .first;
      expect(find.descendant(of: row, matching: find.byType(PetalIconButton)), findsNothing);
      final toggle = find.descendant(of: row, matching: find.byType(PetalSwitch));
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(HomeLayout.instance.hidden, contains('deck'));
      // Continue Watching is pinned, so exercise reordering with a movable section.
      final upcoming = find
          .ancestor(of: find.text('Upcoming'), matching: find.byType(Row))
          .first;
      final before = HomeLayout.instance.order.indexOf('upcoming');
      await tester.tap(
        find.descendant(of: upcoming, matching: find.byIcon(LucideIcons.arrowUp)),
      );
      await tester.pumpAndSettle();
      expect(HomeLayout.instance.order.indexOf('upcoming'), before - 1);
      expect(find.text('Continue Watching'), findsOneWidget);
    },
  );
}
