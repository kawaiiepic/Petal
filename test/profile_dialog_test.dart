import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/widgets/profile/profile_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

void main() {
  testWidgets(
    'profile creation validates names and retains input after a failed request',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final attempts = <String>[];
      await tester.pumpWidget(
        ShadcnApp(
          localizationsDelegates: const [
            ios.DefaultCupertinoLocalizations.delegate,
          ],
          home: Center(
            child: ProfileCard(
              id: '',
              name: 'New profile',
              avatar: null,
              add: true,
              onCreate: (name) async {
                attempts.add(name);
                if (attempts.length == 1) throw StateError('internal details');
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('New profile'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 310);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(attempts, isEmpty);
      expect(find.text('Enter a profile name.'), findsOneWidget);
      final input = find.byType(EditableText);
      await tester.enterText(input, '  Mia  ');
      await tester.testTextInput.receiveAction(ios.TextInputAction.done);
      await tester.pumpAndSettle();
      expect(attempts, ['Mia']);
      expect(find.textContaining('Couldn’t create'), findsOneWidget);
      expect(find.textContaining('internal details'), findsNothing);
      expect(tester.widget<EditableText>(input).controller.text, '  Mia  ');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(attempts, ['Mia', 'Mia']);
      expect(find.byType(ios.CupertinoAlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'creating a profile submits the edited name and dismisses the dialog',
    (tester) async {
      String? submitted;
      await tester.pumpWidget(
        ShadcnApp(
          localizationsDelegates: const [
            ios.DefaultCupertinoLocalizations.delegate,
          ],
          home: Center(
            child: ProfileCard(
              id: '',
              name: 'New Profile',
              avatar: '',
              add: true,
              onCreate: (name) async => submitted = name,
            ),
          ),
        ),
      );
      await tester.tap(find.text('New Profile'));
      await tester.pumpAndSettle();
      expect(find.byType(ios.CupertinoAlertDialog), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '  Alice  ');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(submitted, 'Alice');
      expect(find.byType(ios.CupertinoAlertDialog), findsNothing);
    },
  );
}
