import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/pages/offline_page.dart';
import 'package:petal/pages/splash_screen.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets(
    'slow startup keeps the launch mark centered with reduced motion',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        const ShadcnApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(390, 844),
              padding: EdgeInsets.only(top: 54, bottom: 34),
              disableAnimations: true,
            ),
            child: SplashScreen(),
          ),
        ),
      );
      final logo = find.descendant(
        of: find.byType(SplashScreen),
        matching: find.byType(FadeTransition),
      );
      expect(tester.getCenter(logo), const Offset(195, 422));
      expect(tester.widget<FadeTransition>(logo).opacity.value, 1);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Connecting to Petal…'), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Connecting to Petal…'), findsOneWidget);
      expect(tester.getCenter(logo), const Offset(195, 422));
      expect(tester.widget<FadeTransition>(logo).opacity.value, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('startup stays retryable when profiles fail after verification', (
    tester,
  ) async {
    var offline = true;
    final adapter = RecordingAdapter()
      ..respond = (request) {
        if (request.uri.path == '/users/verify')
          return jsonBody({
            'success': true,
            'user': {'id': 'reader'},
          });
        if (request.uri.path == '/profiles') {
          if (offline) return jsonBody({}, status: 503);
          return jsonBody({
            'result': [
              {
                'id': 'p1',
                'name': 'Reader',
                'user_id': 'reader',
                'created_at': '',
              },
            ],
          });
        }
        return jsonBody({'result': []});
      };
    BackendApi.dio = Dio()..httpClientAdapter = adapter;
    addTearDown(() => BackendApi.dio.close());
    await tester.pumpWidget(
      glass.LiquidGlassWidgets.wrap(
        theme: glass.GlassThemeData.simple(quality: glass.GlassQuality.minimal),
        child: const ShadcnApp(home: OfflinePage()),
      ),
    );
    expect(find.byType(SplashScreen), findsOneWidget);
    final pending = Api.restoreSession();
    await tester.pump(const Duration(milliseconds: 100));
    await pending;
    await tester.pumpAndSettle();
    expect(BackendApi.authState.initializing, isTrue);
    expect(BackendApi.authState.loggedIn, isFalse);
    expect(find.text('Retry'), findsOneWidget);
    offline = false;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(adapter.count('/profiles'), 2);
    expect(BackendApi.authState.initializing, isFalse);
    expect(BackendApi.profileCacheKey, 'reader:p1');
    expect(Api.restoreFailed.value, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
