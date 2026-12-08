import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/widgets/watch_party_dialog.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets(
    'an invite opens the host episode through the normal player route',
    (tester) async {
      final adapter = RecordingAdapter()
        ..respond = (_) => jsonBody({'media': 42, 'season': 1, 'episode': 2});
      BackendApi.dio = Dio()..httpClientAdapter = adapter;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => CupertinoButton(
              onPressed: () => joinWatchParty(context),
              child: const Text('Join watch party'),
            ),
          ),
          GoRoute(
            path: '/player',
            builder: (_, state) => Text(state.uri.toString()),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(CupertinoApp.router(routerConfig: router));
      await tester.tap(find.text('Join watch party'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'abcd12345678');
      await tester.pump();
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();
      expect(
        adapter.requests.single.path,
        endsWith('/watch-parties/ABCD12345678'),
      );
      expect(
        Uri.parse(tester.widget<Text>(find.textContaining('/player?')).data!)
            .queryParameters,
        {'media': '42', 's': '1', 'e': '2', 'party': 'ABCD12345678'},
      );
    },
  );
}
