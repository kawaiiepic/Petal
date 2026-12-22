import 'package:flutter/cupertino.dart' show DefaultCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/api/playback_preferences.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/settings/playback_preferences_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget app(Widget child) => glass.LiquidGlassWidgets.wrap(
  theme: glass.GlassThemeData.simple(quality: glass.GlassQuality.minimal),
  child: ShadcnApp(
    localizationsDelegates: const [DefaultCupertinoLocalizations.delegate],
    home: Scaffold(child: child),
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets(
    'playback editor validates presets and preserves custom values on compact screens',
    (tester) async {
      await PlaybackPreferences.instance.update(
        audio: 'en',
        subtitle: 'en',
        enabled: true,
        rate: 1,
        delay: 0,
      );
      await tester.pumpWidget(
        app(const SingleChildScrollView(child: PlaybackPreferencesCard())),
      );
      await tester.pumpAndSettle();
      expect(find.text('Audio language'), findsOneWidget);
      expect(find.text('Subtitle language'), findsOneWidget);
      Future<void> choose(String current, String choice) async {
        await tester.tap(find.text(current).first);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(choice).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text(choice).last);
        await tester.pumpAndSettle();
      }

      await choose('English', 'Japanese');
      await choose('English', 'German');
      await choose('Normal (1×)', '1.5×');
      await tester.enterText(find.byType(PetalTextField), '.3');
      await tester.tap(find.byIcon(LucideIcons.plus));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save playback preferences'));
      await tester.tap(find.text('Save playback preferences'));
      await tester.pumpAndSettle();
      expect(PlaybackPreferences.instance.audioLanguage, 'ja');
      expect(PlaybackPreferences.instance.subtitleLanguage, 'de');
      expect(PlaybackPreferences.instance.speed, 1.5);
      expect(PlaybackPreferences.instance.subtitleDelay, .4);
      await tester.ensureVisible(find.text('1.5×'));
      await choose('1.5×', 'Custom');
      await tester.enterText(find.byType(PetalTextField).first, '900');
      await tester.ensureVisible(find.text('Save playback preferences'));
      await tester.tap(find.text('Save playback preferences'));
      await tester.pumpAndSettle();
      expect(PlaybackPreferences.instance.speed, 1.5);
      expect(find.textContaining('Choose a playback speed'), findsOneWidget);
      // Reopen in a compact layout with non-preset preferences.
      await tester.pumpWidget(const SizedBox.shrink());
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 660);
      addTearDown(tester.view.reset);
      final prefs = PlaybackPreferences.instance;
      await prefs.update(
        audio: 'pt-br',
        subtitle: 'fi',
        rate: 1.33,
        delay: -0.25,
        size: 30,
        outline: 1.5,
        bottom: 28,
      );
      await tester.pumpWidget(
        app(const SingleChildScrollView(child: PlaybackPreferencesCard())),
      );
      await tester.pumpAndSettle();
      expect(find.text('pt-br'), findsOneWidget);
      expect(find.text('fi'), findsOneWidget);
      expect(find.text('1.33'), findsOneWidget);
      final slider = find.byType(glass.GlassSlider).first;
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      await tester.drag(slider, const Offset(56, 0));
      await tester.pumpAndSettle();
      final size = tester.widget<Text>(find.text('Preview')).style!.fontSize!;
      expect(size, greaterThan(30));
      expect(prefs.subtitleSize, 30);
      await tester.ensureVisible(find.text('Save playback preferences'));
      await tester.tap(find.text('Save playback preferences'));
      await tester.pumpAndSettle();
      expect(prefs.subtitleSize, size);
      expect(prefs.audioLanguage, 'pt-br');
      expect(prefs.subtitleLanguage, 'fi');
      expect(prefs.speed, 1.33);
      expect(prefs.subtitleDelay, -.25);
      expect(prefs.subtitleOutline, 1.5);
      expect(prefs.subtitleBottom, 28);
    },
  );
}
