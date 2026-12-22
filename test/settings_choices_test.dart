import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/external_player.dart';
import 'package:petal/api/offline_progress_sync.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/settings/offline_sync_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'external playback only offers compatible players',
    (tester) async {
      final platform = defaultTargetPlatform;
      final choices = switch (platform) {
        TargetPlatform.iOS => ['Disabled', 'Outplayer'],
        TargetPlatform.android => ['Disabled', 'MX Player'],
        _ => ['Disabled'],
      };
      SharedPreferences.setMockInitialValues({
        'external_player': platform == TargetPlatform.iOS
            ? 'MX Player'
            : 'Outplayer',
      });
      expect(ExternalPlayer.options.keys, choices);
      expect(await ExternalPlayer.isEnabled(), isFalse);
      if (ExternalPlayer.isMobile) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(ExternalPlayer.prefsKey, choices.last);
        expect(await ExternalPlayer.selected(), choices.last);
        expect(await ExternalPlayer.isEnabled(), isTrue);
      }
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
      TargetPlatform.linux,
    }),
  );

  testWidgets('pending progress stays queued until discard is confirmed', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'offline.sync.enabled': true});
    final sync = OfflineProgressSync.instance;
    await sync.load();
    await sync.record(profileKey: 'sample', mediaId: 12, completion: .5);
    await tester.pumpWidget(
      const ShadcnApp(
        localizationsDelegates: [ios.DefaultCupertinoLocalizations.delegate],
        home: Scaffold(child: OfflineSyncCard()),
      ),
    );
    await tester.pumpAndSettle();
    for (final choice in ['Keep sync on', 'Discard and turn off']) {
      await tester.tap(find.byType(PetalSwitch));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 unsynced update'), findsOneWidget);
      expect(sync.pending, 1);
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
      expect(sync.enabled, choice == 'Keep sync on');
      expect(sync.pending, choice == 'Keep sync on' ? 1 : 0);
    }
  });
}
