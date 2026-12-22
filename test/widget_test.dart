import 'package:flutter/cupertino.dart' show DefaultCupertinoLocalizations;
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
          child: const ShadcnApp(
            localizationsDelegates: [DefaultCupertinoLocalizations.delegate],
            home: LoginPage(),
          ),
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
      await tester.tap(find.text('Sign-in help'));
      await tester.pumpAndSettle();
      expect(find.text('Open Discord'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(adapter.requests, hasLength(1));
      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();
      expect(inputs, findsNWidgets(3));
      expect(tester.widget<EditableText>(inputs.last).controller.text, isEmpty);
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a username.'), findsOneWidget);
      expect(adapter.requests, hasLength(1));
      expect(
        tester.widget<EditableText>(inputs.first).focusNode.hasFocus,
        isTrue,
      );
      expect(
        tester.getBottomLeft(find.text('Enter a username.')).dy,
        lessThan(tester.getTopLeft(inputs.at(1)).dy),
      );
      await tester.enterText(inputs.first, 'viewer');
      await tester.pumpAndSettle();
      expect(find.text('Enter a username.'), findsNothing);
      expect(
        tester.widget<EditableText>(inputs.at(1)).controller.text,
        '  viewer@example.org ',
      );
      adapter.respond = (_) => jsonBody({}, status: 403);
      await tester.enterText(inputs.last, 'sample-password');
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('New accounts are unavailable'),
        findsOneWidget,
      );
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 300);
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Already a member? Sign in'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'phone keyboard leaves the focused field and submit action visible',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        glass.LiquidGlassWidgets.wrap(
          theme: glass.GlassThemeData.simple(
            quality: glass.GlassQuality.minimal,
          ),
          child: const ShadcnApp(
            localizationsDelegates: [DefaultCupertinoLocalizations.delegate],
            home: LoginPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();
      final inputs = find.byType(EditableText);
      await tester.enterText(inputs.first, 'viewer');
      tester.view.viewInsets = const FakeViewPadding(bottom: 335);
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(inputs.first).focusNode.hasFocus,
        isTrue,
      );
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(inputs.at(1)).focusNode.hasFocus,
        isTrue,
      );
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text('Create account')).dy,
        lessThan(844 - 335),
      );
      expect(tester.getTopLeft(inputs.first).dy, greaterThan(0));
      expect(tester.takeException(), isNull);
    },
  );
}
