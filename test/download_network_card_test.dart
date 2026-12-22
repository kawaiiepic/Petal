import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/pages/settings_page.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'storage reflects the Downloads Wi-Fi preference and wait state',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      addTearDown(() {
        DownloadManager.wifiOnly.value = false;
        DownloadManager.waitingForWifi.value = false;
      });
      await tester.pumpWidget(
        const ShadcnApp(
          localizationsDelegates: [ios.DefaultCupertinoLocalizations.delegate],
          home: SettingsPage(category: SettingsCategory.storage),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Download on Wi-Fi only'), findsOneWidget);
      expect(
        tester.widget<PetalSwitch>(find.byType(PetalSwitch).first).value,
        isFalse,
      );
      DownloadManager.wifiOnly.value = true;
      DownloadManager.waitingForWifi.value = true;
      await tester.pump();
      expect(
        tester.widget<PetalSwitch>(find.byType(PetalSwitch).first).value,
        isTrue,
      );
      expect(find.textContaining('Waiting for Wi-Fi'), findsOneWidget);
    },
  );
}
