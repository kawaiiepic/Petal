import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/pages/dashboard/search_results_page.dart';
import 'package:petal/pages/public_profile_page.dart';
import 'package:petal/widgets/search/profile_result_row.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets('follow from search and unfollow from the profile stay in sync', (
    tester,
  ) async {
    final auth = BackendApi.authState;
    auth.setLoggedIn({'id': 'account'});
    auth.setProfile(
      Profile(id: 'me', userId: 'account', name: 'Me', createdAt: ''),
    );
    addTearDown(() => auth.setLoggedIn(null));
    final writes = <String>[];
    final cursors = <String?>[];
    const alex = {'id': 'alex', 'name': 'Alex', 'following': false};
    BackendApi.dio = Dio()
      ..httpClientAdapter = (RecordingAdapter()
        ..respond = (request) {
          if (request.path.endsWith('/social/profiles')) {
            expect(request.queryParameters['follower_id'], 'me');
            return jsonBody({
              'result': [
                alex,
                {'id': 'me', 'name': 'Me'},
              ],
            });
          }
          if (request.path.endsWith('/track/states/alex')) {
            final cursor = request.queryParameters['cursor'] as String?;
            cursors.add(cursor);
            return jsonBody({
              'result': [],
              if (cursor == null) 'next_cursor': 'next',
            });
          }
          if (request.path.endsWith('/social/profiles/alex')) {
            return jsonBody({'result': alex});
          }
          if (request.path.endsWith('/social/follows/alex')) {
            writes.add(request.method);
            final payload = request.method == 'PUT'
                ? request.data as Map
                : request.queryParameters;
            expect(payload['follower_id'], 'me');
            return jsonBody({});
          }
          return jsonBody({'results': [], 'result': []});
        });
    final router = GoRouter(
      initialLocation: '/search?q=alex',
      routes: [
        GoRoute(
          path: '/search',
          builder: (_, _) => const SearchResultsPage(query: 'alex'),
        ),
        GoRoute(
          path: '/profile/:id',
          builder: (_, state) =>
              PublicProfilePage(profileId: state.pathParameters['id']!),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      TvLayout(
        screenType: ScreenType.mobile,
        child: ShadcnApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ProfileResultRow), findsNWidgets(2));
    expect(
      find.text('Follow'),
      findsOneWidget,
    ); // Never offer to follow yourself.

    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();
    expect(writes, ['PUT']);
    expect(router.state.uri.path, '/search');
    expect(find.text('Following'), findsOneWidget);

    await tester.tap(find.text('Alex'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/profile/alex');
    expect(cursors, [null, 'next']);
    expect(find.text('Following'), findsOneWidget);
    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    expect(writes, ['PUT', 'DELETE']);
    expect(find.text('Follow'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Follow'), findsOneWidget);
  });
}
