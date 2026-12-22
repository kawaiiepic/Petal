import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/pages/login_page.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

void main() {
  final adapter = RecordingAdapter();
  setUpAll(() => BackendApi.dio = Dio()..httpClientAdapter = adapter);

  testWidgets(
    'glass sign-in form validates before sending and keeps passwords intact',
    (tester) async {
      adapter.respond = (_) => jsonBody({}, status: 401);
      await tester.pumpWidget(
        glass.LiquidGlassWidgets.wrap(
          theme: glass.GlassThemeData.simple(
            quality: glass.GlassQuality.minimal,
          ),
          child: const ShadcnApp(home: LoginPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(glass.GlassContainer), findsWidgets);
      expect(find.byType(glass.GlassTextField), findsNWidgets(2));
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(adapter.requests, isEmpty);
      final inputs = find.byType(EditableText);
      await tester.enterText(inputs.first, '  viewer@example.org ');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pump();
      expect(adapter.requests, isEmpty);
      expect(
        tester.widget<EditableText>(inputs.last).focusNode.hasFocus,
        isTrue,
      );
      await tester.enterText(inputs.last, ' secret ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(adapter.requests.single.data, {
        'email': 'viewer@example.org',
        'password': ' secret ',
      });
      expect(
        find.text('Check your email and password and try again.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();
      expect(inputs, findsNWidgets(3));
      expect(tester.widget<EditableText>(inputs.last).controller.text, isEmpty);
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a username.'), findsOneWidget);
      expect(adapter.requests, hasLength(1));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 300);
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Already a member? Sign in'));
      expect(tester.takeException(), isNull);
    },
  );
}
