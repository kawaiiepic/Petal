import 'package:flutter/cupertino.dart' show DefaultCupertinoLocalizations;
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/widgets/media/media_shelf.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

void main() {
  testWidgets(
    'a standalone sheet has a visible Done action below the iPhone status bar',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 852);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ShadcnApp(
          localizationsDelegates: const [
            DefaultCupertinoLocalizations.delegate,
          ],
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(393, 852),
              padding: EdgeInsets.only(top: 59, bottom: 34),
              viewPadding: EdgeInsets.only(top: 59, bottom: 34),
            ),
            child: const Scaffold(
              headers: [
                PetalNavigationBar(title: Text('Comments'), dismissible: true),
              ],
              child: SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Done')).dy, greaterThanOrEqualTo(59));
      expect(find.bySemanticsLabel('Back'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'phone shelves use compact gaps without stretching wide artwork',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 852);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ShadcnApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: MediaShelf(
              orientation: Orientation.landscape,
              itemCount: 4,
              itemBuilder: (_, index) =>
                  ColoredBox(key: ValueKey('item-$index'), color: Colors.pink),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final first = tester.getRect(find.byKey(const ValueKey('item-0')));
      final second = tester.getRect(find.byKey(const ValueKey('item-1')));
      expect(first.width / first.height, closeTo(16 / 9, .001));
      expect(first.width, lessThan(320));
      expect(second.left - first.right, closeTo(8, .001));
      expect(first.left, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
