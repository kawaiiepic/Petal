import 'package:petal/models/watch_history/watch_history_item.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/app/petal_app.dart';
import 'package:petal/models/library/title_rating.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/profile.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

void main() {
  final adapter = RecordingAdapter();
  setUpAll(() => BackendApi.dio = Dio()..httpClientAdapter = adapter);
  testWidgets(
    'failed saves restore the previous library state and report failure',
    (tester) async {
      adapter.respond = (_) => jsonBody({}, status: 503);
      BackendApi.authState.setLoggedIn({'id': 'viewer'});
      BackendApi.authState.setProfile(
        Profile(id: 'p', userId: 'viewer', name: 'Test', createdAt: ''),
      );
      await tester.pumpWidget(
        ShadcnApp(
          navigatorKey: PetalApp.rootNavigatorKey,
          home: const SizedBox(),
        ),
      );
      UserLibrary.watchlist.value = {'movie:42', 'show:9'};
      UserLibrary.ratings.value = {'movie:42': TitleRating.like};
      await tester.runAsync(
        () => UserLibrary.toggleWatchlist(42, MediaType.movie),
      );
      await tester.pumpAndSettle();
      expect(UserLibrary.watchlist.value, {'movie:42', 'show:9'});
      expect(find.text('Watchlist change couldn’t be saved'), findsOneWidget);
      await tester.runAsync(() => UserLibrary.setRating(42, MediaType.movie, TitleRating.love));
      await tester.pumpAndSettle();
      expect(UserLibrary.ratingFor(42, MediaType.movie), TitleRating.like);
      expect(find.text('Rating couldn’t be saved'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('finishing a title takes it off the watchlist', (tester) async {
    var fail = false;
    adapter.respond = (request) => jsonBody(
      {'result': []},
      status: fail && request.path.contains('/library/') ? 503 : 200,
    );
    BackendApi.authState.setLoggedIn({'id': 'viewer'});
    BackendApi.authState.setProfile(
      Profile(id: 'q', userId: 'viewer', name: 'Test', createdAt: ''),
    );
    addTearDown(() => BackendApi.authState.setLoggedIn(null));
    await tester.pumpWidget(
      ShadcnApp(
        navigatorKey: PetalApp.rootNavigatorKey,
        home: const SizedBox(),
      ),
    );
    await tester.pumpAndSettle();
    UserLibrary.watchlist.value = {'movie:42', 'show:9'};
    BackendCache.continueWatching.value = [];

    Future<void> play(double value) => tester.runAsync(() async {
      await BackendApi.setProgress(42, MediaType.movie, value, refresh: false);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await play(.5);
    expect(UserLibrary.openWatchlist().map((t) => t.tmdbId), [42, 9]);
    fail = true;
    await play(.95);
    expect(UserLibrary.watchlist.value, contains('movie:42'));
    expect(UserLibrary.openWatchlist().map((t) => t.tmdbId), [9]);
    fail = false;
    await play(1);
    expect(UserLibrary.watchlist.value, {'show:9'});

    BackendCache.watchHistory.value = [
      WatchHistoryItem(
        tmdbId: 42,
        mediaType: MediaType.movie,
        completion: 1,
        updatedAt: DateTime.utc(2026),
      ),
    ];
    await UserLibrary.toggleWatchlist(42, MediaType.movie);
    expect(UserLibrary.watchlist.value, {'show:9'});
    await tester.pumpAndSettle();
    expect(find.text('Already watched'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });
}
