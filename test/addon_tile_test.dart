import 'package:flutter_test/flutter_test.dart';
import 'package:petal/widgets/addons/addon_tile.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

void main() {
  testWidgets(
    'a built-in catalog tile lets users manage features, not remove it',
    (tester) async {
      bool? nextValue;
      await tester.pumpWidget(
        ShadcnApp(
          home: AddonTile(
            name: 'Petal Catalog',
            features: [
              (
                label: 'Trending TV',
                enabled: true,
                change: (enabled) async {
                  nextValue = enabled;
                },
              ),
            ],
          ),
        ),
      );

      expect(find.text('Petal Catalog'), findsOneWidget);
      expect(find.byIcon(LucideIcons.trash2), findsNothing);
      expect(find.text('Trending TV'), findsNothing);
      await tester.tap(find.byIcon(LucideIcons.slidersHorizontal));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trending TV'));
      await tester.pumpAndSettle();
      expect(nextValue, isFalse);
    },
  );
}
