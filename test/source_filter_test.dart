import 'package:flutter_test/flutter_test.dart';
import 'package:petal/widgets/streams/source_filter.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

void main() {
  testWidgets('long provider names remain accessible on a compact phone', (
    tester,
  ) async {
    const long = 'Cinema Library and Community Editions';
    String? selected;
    await tester.pumpWidget(
      ShadcnApp(
        home: Center(
          child: SizedBox(
            width: 270,
            child: StatefulBuilder(
              builder: (context, setState) => SourceFilter(
                providers: const {'garden': 'Garden', 'cinema': long},
                selected: selected,
                onChanged: (id) => setState(() => selected = id),
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> choose(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await choose('All add-ons');
    await choose(long);
    expect(selected, 'cinema');
    await choose(long);
    await choose('All add-ons');
    expect(selected, isNull);
    expect(tester.takeException(), isNull);
  }, variant: const TargetPlatformVariant({TargetPlatform.iOS}));
}
