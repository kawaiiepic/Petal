import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/widgets/profile/profile_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

void main() {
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
