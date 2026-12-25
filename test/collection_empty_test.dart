import 'package:flutter/cupertino.dart' show DefaultCupertinoLocalizations;
import 'package:petal/models/profile.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/watch_history/episode_progress.dart';
import 'package:petal/models/watch_history/watch_history_item.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:sizer/sizer.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/models/library/collection_section.dart';
import 'package:petal/pages/collection_home_page.dart';
import 'package:petal/widgets/collection/library_poster_card.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

void main() {
  final adapter = RecordingAdapter();
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    BackendApi.dio = Dio()..httpClientAdapter = adapter;
  });
  setUp(() {
    UserLibrary.watchlist.value = {};
    BackendCache.watchHistory.value = [];
    BackendCache.continueWatching.value = [];
  });
  Future<void> open(WidgetTester tester, CollectionSection section) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: section.route,
      routes: [
        for (final s in CollectionSection.values)
          GoRoute(
            path: s.route,
            builder: (_, _) => CollectionHomePage(section: s),
          ),
        GoRoute(
          path: '/search',
          builder: (_, _) => const Text('Search destination'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      TvLayout(
        screenType: ScreenType.mobile,
        child: ShadcnApp.router(
          routerConfig: router,
          localizationsDelegates: const [
            DefaultCupertinoLocalizations.delegate,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('empty watchlist opens search', (tester) async {
    await open(tester, CollectionSection.watchlist);
    await tester.tap(find.text('Find a title'));
    await tester.pumpAndSettle();
    expect(find.text('Search destination'), findsOneWidget);
  });

  testWidgets('resume page links to saved titles and filtered list can reset', (
    tester,
  ) async {
    UserLibrary.watchlist.value = {'movie:10'};
    await open(tester, CollectionSection.watching);
    await tester.tap(find.text('Open watchlist'));
    await tester.pumpAndSettle();
    expect(find.byType(LibraryPosterCard), findsOneWidget);
    await tester.tap(find.text('TV Shows'));
    await tester.pumpAndSettle();
    expect(find.text('No TV shows here'), findsOneWidget);
    await tester.tap(find.text('Show all titles'));
    await tester.pumpAndSettle();
    expect(find.byType(LibraryPosterCard), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('watchlist hides watched titles and removes them on request', (
    tester,
  ) async {
    adapter.requests.clear();
    BackendApi.authState.setLoggedIn({'id': 'user'});
    BackendApi.authState.setProfile(
      Profile(id: 'list', userId: 'user', name: 'list', createdAt: ''),
    );
    addTearDown(() => BackendApi.authState.setLoggedIn(null));
    final cards = find.byType(LibraryPosterCard);
    await open(tester, CollectionSection.watchlist);
    UserLibrary.watchlist.value = {'movie:10', 'show:11', 'movie:12', 'show:13'};
    BackendCache.watchHistory.value = [
      // A partly watched first episode stays listed.
      WatchHistoryItem(
        tmdbId: 13,
        mediaType: MediaType.show,
        completion: .5,
        updatedAt: DateTime.utc(2026),
        episodes: [EpisodeProgress(season: 1, episode: 1, completion: .5)],
      ),
      WatchHistoryItem(
        tmdbId: 11,
        mediaType: MediaType.show,
        completion: 1,
        updatedAt: DateTime.utc(2026),
        episodes: [EpisodeProgress(season: 1, episode: 1, completion: 1)],
      ),
      WatchHistoryItem(
        tmdbId: 12,
        mediaType: MediaType.movie,
        completion: 1,
        updatedAt: DateTime.utc(2026),
      ),
    ];
    await tester.pumpAndSettle();
    expect(cards, findsNWidgets(2));
    await tester.tap(find.text('Show watched (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Hide watched (2)'), findsOneWidget);

    await tester.tap(find.text('Remove watched'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(UserLibrary.watchlist.value.length, 4);

    await tester.tap(find.text('Remove watched'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(UserLibrary.watchlist.value, {'movie:10', 'show:13'});
    final writes = adapter.requests.where((r) => r.method == 'PUT');
    expect(writes.map((r) => r.uri.path.split('/').skip(4).join('/')).toSet().length, 2);
    expect(writes.every((r) => r.data['watchlisted'] == false), isTrue);
    expect(find.text('Remove watched'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
