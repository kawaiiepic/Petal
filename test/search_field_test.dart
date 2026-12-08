import 'package:flutter_test/flutter_test.dart';
import 'package:petal/widgets/search/search_field.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

void main() {
  testWidgets('search waits for active IME composition to finish', (
    tester,
  ) async {
    final queries = <String>[];
    await tester.pumpWidget(
      ShadcnApp(home: SearchField(onQueryChanged: queries.add)),
    );
    await tester.enterText(find.byType(EditableText), 'A');
    final controller = tester
        .widget<EditableText>(find.byType(EditableText))
        .controller;
    await tester.pump(const Duration(milliseconds: 100));
    controller.value = const TextEditingValue(
      text: 'Arrival',
      selection: TextSelection.collapsed(offset: 7),
      composing: TextRange(start: 0, end: 7),
    );
    await tester.pump(const Duration(milliseconds: 350));
    expect(queries, isEmpty);

    controller.clearComposing();
    await tester.pump(const Duration(milliseconds: 350));
    expect(queries, ['Arrival']);
    controller.selection = const TextSelection.collapsed(offset: 0);
    await tester.pump(const Duration(milliseconds: 350));
    expect(queries, ['Arrival']);
  });
}
