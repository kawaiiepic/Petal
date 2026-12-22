import 'package:flutter/cupertino.dart' show DefaultCupertinoLocalizations;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:petal/pages/home_customization_page.dart';
import 'package:petal/api/home_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

void main() {
  testWidgets('phone drag moves a shelf past other rows and preserves pins', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final layout = HomeLayout.instance;
    await layout.reset();
    final deck = layout.order.indexOf('deck');
    await tester.pumpWidget(
      ShadcnApp(
        localizationsDelegates: const [DefaultCupertinoLocalizations.delegate],
        home: Scaffold(
          child: MediaQuery(
            data: const MediaQueryData(size: Size(320, 700)),
            child: const HomeCustomizationPage(popup: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(LucideIcons.arrowUp), findsNothing);
    final handle = find.byIcon(LucideIcons.menu).first;
    final drag = await tester.startGesture(tester.getCenter(handle));
    await tester.pump();
    await drag.moveBy(const Offset(0, 144));
    await tester.pump(const Duration(milliseconds: 300));
    await drag.up();
    await tester.pumpAndSettle();
    expect(layout.movable.indexOf('stats'), greaterThanOrEqualTo(2));
    expect(layout.order.indexOf('deck'), deck);
    final mouse = await tester.startGesture(
      tester.getCenter(handle),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await mouse.moveBy(const Offset(0, 110));
    await tester.pump(const Duration(milliseconds: 300));
    await mouse.up();
    await tester.pumpAndSettle();
    expect(layout.movable.indexOf('upcoming'), greaterThanOrEqualTo(1));
    final restored = HomeLayout();
    await restored.load();
    expect(restored.order, layout.order);
    final restore = find.text('Restore defaults');
    await tester.scrollUntilVisible(restore, 220);
    await tester.tap(restore);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(layout.order, restored.order);
    await tester.tap(restore);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(layout.order, HomeLayout.labels.keys.toList());
    expect(tester.takeException(), isNull);
  });
}
