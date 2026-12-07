import 'package:flutter_test/flutter_test.dart';
import 'package:petal/models/addon.dart';
import 'package:petal/widgets/addons/addon_tile.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

void main() {
  testWidgets('required Cinemeta cannot be removed or have catalogs disabled', (
    tester,
  ) async {
    final addon =
        Addon.fromJson({
            'id': 'addon',
            'user_id': 'user',
            'manifest_url': 'https://v3-cinemeta.strem.io/manifest.json',
            'forced': true,
            'resources': ['catalog'],
          })
          ..manifest = {
            'name': 'Cinemeta',
            'resources': ['catalog'],
          };
    await tester.pumpWidget(
      Sizer(
        builder: (_, _, _) => ShadcnApp(
          home: AddonTile(addon: addon, onRemove: () => fail('Removed')),
        ),
      ),
    );
    expect(find.text('Cinemeta'), findsOneWidget);
    expect(find.byIcon(LucideIcons.lock), findsOneWidget);
    expect(find.byIcon(LucideIcons.circleX), findsNothing);
    final catalog = find.byType(Toggle);
    expect(tester.widget<Toggle>(catalog).onChanged, isNull);
    await tester.tap(catalog, warnIfMissed: false);
    expect(addon.enabledResources, contains('catalog'));
  });
}
