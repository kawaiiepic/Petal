import 'package:flutter/cupertino.dart' show DefaultCupertinoLocalizations;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/widgets/focus_lift.dart';
import 'package:petal/widgets/media/media_shelf.dart';
import 'package:petal/widgets/overview/overview_synopsis.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

void main() {
  testWidgets('focused items lift and open from the keyboard or a gamepad', (
    tester,
  ) async {
    final opened = <int>[];
    await tester.pumpWidget(
      ShadcnApp(
        home: Row(
          children: [
            for (final id in [1, 2])
              FocusLift(
                onTap: () => opened.add(id),
                builder: (_, lifted) => SizedBox.square(
                  dimension: 80,
                  child: Text('$id ${lifted ? 'up' : 'down'}'),
                ),
              ),
          ],
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.text('1 up'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('1 down'), findsOneWidget);
    expect(find.text('2 up'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonA);
    expect(opened, [1, 2]);
  });

  testWidgets('a row opens at its leading card and follows it', (tester) async {
    Widget shelf(int leading) => ShadcnApp(
      home: MediaShelf(
        orientation: Orientation.landscape,
        cardWidth: 200,
        cardHeight: 112,
        spacing: 10,
        captionHeight: 40,
        padding: EdgeInsets.zero,
        leadingIndex: leading,
        itemCount: 20,
        itemBuilder: (_, index) => Text('Card $index'),
      ),
    );
    await tester.pumpWidget(shelf(5));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Card 5')).dx, closeTo(0, .1));
    await tester.pumpWidget(shelf(6));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Card 6')).dx, closeTo(0, .1));
  });

  testWidgets('only a synopsis that is cut off offers the full text', (
    tester,
  ) async {
    Widget synopsis(String text) => ShadcnApp(
      localizationsDelegates: const [DefaultCupertinoLocalizations.delegate],
      home: SizedBox(
        width: 300,
        child: OverviewSynopsis(title: 'Example', text: text),
      ),
    );
    await tester.pumpWidget(synopsis('Short.'));
    expect(find.text('more'), findsNothing);
    final long = 'A much longer synopsis. ' * 20;
    await tester.pumpWidget(synopsis(long));
    await tester.tap(find.text('more'));
    await tester.pumpAndSettle();
    expect(find.text('Done'), findsOneWidget);
    expect(find.text(long), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
