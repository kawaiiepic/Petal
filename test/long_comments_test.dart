import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/pages/comments_page.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets('a long thread reveals later replies and keeps the draft', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    BackendApi.dio = Dio()
      ..httpClientAdapter = (RecordingAdapter()
        ..respond = (_) => jsonBody({
          'result': [
            for (var i = 1; i <= 21; i++)
              {
                'id': 'c$i',
                'profile_id': 'p$i',
                'name': 'Alexandra Delacroix-Williams',
                'body': 'Comment number $i',
                'created_at': 1700000000,
              },
          ],
        }));
    await tester.pumpWidget(
      ShadcnApp(
        localizationsDelegates: const [
          ios.DefaultCupertinoLocalizations.delegate,
        ],
        home: const CommentsPage(
          mediaType: 'show',
          tmdbId: 42,
          title: 'The Last Summer',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'Unfinished reply');
    await tester.pump();
    expect(find.text('Comment number 21'), findsNothing);
    await tester.ensureVisible(find.text('Show more comments'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show more comments'));
    await tester.pumpAndSettle();
    expect(find.text('Comment number 21'), findsOneWidget);
    expect(find.text('Show more comments'), findsNothing);
    expect(find.text('Unfinished reply'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
