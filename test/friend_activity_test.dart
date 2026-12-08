import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/widgets/friend_activity.dart';
import 'package:petal/widgets/home/home_shelf_skeleton.dart';
import 'package:petal/widgets/social/friend_activity_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

void main() {
  final adapter = RecordingAdapter();
  setUpAll(() => BackendApi.dio = Dio()..httpClientAdapter = adapter);
  setUp(() {
    BackendApi.authState.setLoggedIn({'id': 'user'});
    BackendApi.authState.setProfile(
      Profile(id: 'profile', userId: 'user', name: 'Viewer', createdAt: ''),
    );
  });
  tearDown(() => BackendApi.authState.setLoggedIn(null));

  testWidgets('empty friend activity leaves no heading or space', (
    tester,
  ) async {
    final pending = Completer<ResponseBody>();
    adapter.respond = (_) => pending.future;
    await tester.pumpWidget(
      const ShadcnApp(home: Column(children: [FriendActivity()])),
    );
    expect(find.byType(HomeShelfSkeleton), findsOneWidget);

    pending.complete(jsonBody({'result': []}));
    await tester.pumpAndSettle();
    expect(find.text('Friend activity'), findsNothing);
    expect(find.byType(HomeShelfSkeleton), findsNothing);
    expect(tester.getSize(find.byType(FriendActivity)).height, 0);
  });

  testWidgets('failed friend activity can be retried and show results', (
    tester,
  ) async {
    var success = false;
    adapter.respond = (request) {
      if (!request.path.endsWith('/social/activity')) return jsonBody({});
      if (!success) return jsonBody({}, status: 503);
      return jsonBody({
        'result': [
          {
            'profile_id': 'friend',
            'name': 'Friend',
            'tmdb_id': 42,
            'media_type': 'movie',
          },
        ],
      });
    };
    await tester.pumpWidget(const ShadcnApp(home: FriendActivity()));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t load friend activity.'), findsOneWidget);

    success = true;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Friend activity'), findsOneWidget);
    expect(find.byType(FriendActivityCard), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });
}
