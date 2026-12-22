import 'package:petal/pages/settings_page.dart';
import 'package:petal/api/playback_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'playback_preferences_card_test.dart' show app;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets(
    'Save stays reachable on a small iPhone while editing large text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      await PlaybackPreferences.instance.update(delay: 0);
      await tester.pumpWidget(
        app(
          const MediaQuery(
            data: MediaQueryData(
              size: Size(320, 568),
              textScaler: TextScaler.linear(1.8),
            ),
            child: SettingsPage(category: SettingsCategory.playback),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final plus = find.byIcon(LucideIcons.plus);
      await tester.ensureVisible(plus);
      await tester.pumpAndSettle();
      await tester.tap(plus);
      await tester.pumpAndSettle();
      final save = find.text('Save').hitTestable();
      expect(save, findsOneWidget);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(PlaybackPreferences.instance.subtitleDelay, .1);
      expect(save, findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({TargetPlatform.iOS}),
  );
}
