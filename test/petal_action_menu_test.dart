import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

void main() {
  for (final platform in [TargetPlatform.linux, TargetPlatform.iOS]) {
    testWidgets('${platform.name} pickers use the expected popup', (
      tester,
    ) async {
      final desktop = platform == TargetPlatform.linux;
      int? selected;
      await tester.pumpWidget(
        ShadcnApp(
          theme: const ThemeData().copyWith(platform: () => platform),
          home: Scaffold(
            child: Center(
              child: PetalPicker<int>(
                title: 'Sort by',
                value: 1,
                options: const {1: 'Name', 2: 'Date'},
                onChanged: (value) => selected = value,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Name'));
      await tester.pumpAndSettle();
      expect(
        find.byType(ios.CupertinoActionSheet),
        desktop ? findsNothing : findsOneWidget,
      );
      expect(
        find.byType(DropdownMenu),
        desktop ? findsOneWidget : findsNothing,
      );
      if (desktop) {
        final popup = tester.getRect(find.byType(DropdownMenu));
        final anchor = tester.getRect(find.byType(PetalPicker<int>));
        expect(popup.top, greaterThanOrEqualTo(anchor.bottom));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(DropdownMenu), findsNothing);
        expect(selected, isNull);
        await tester.tap(find.text('Name'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Date'));
      await tester.pumpAndSettle();
      expect(selected, 2);
      expect(find.text('Date'), findsNothing);
    });
  }
}
