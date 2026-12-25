import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/release_schedule.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/models/upcoming_item.dart';
import 'package:petal/models/watch_history/episode_progress.dart';
import 'package:petal/models/watch_history/watch_history_item.dart';
import 'package:petal/navigation/notifications_button.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart' show ShadcnApp, SizedBox, Text, TextDirection;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/recording_adapter.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('every title is checked in batches and airing shows stay covered', () async {
    final schedule = ReleaseSchedule();
    await schedule.load();
    final now = DateTime(2026, 12, 25, 12);
    final from = DateTime(2026, 12, 18), to = DateTime(2027, 2, 8);
    final ids = [for (var i = 0; i < 100; i++) 'show:$i'];
    final checked = <String>{};
    var passes = 0, more = true;
    while (more) {
      final pass = schedule.select(ids, now: now, from: from, to: to);
      if (passes == 0) expect(pass.due, ids.take(30));
      if (passes > 0) expect(pass.due, contains('show:5'));
      for (final id in pass.due) {
        checked.add(id);
        schedule.record(id, (
          checked: now,
          next: id == 'show:5' ? DateTime(2027) : null,
          last: null,
          ended: id == 'show:6',
        ));
      }
      more = pass.more;
      expect(++passes, lessThan(5));
    }
    expect(checked, ids.toSet());
    await schedule.save();

    final restored = ReleaseSchedule();
    await restored.load();
    List<String> due(int days) => restored
        .select(ids, now: now.add(Duration(days: days)), from: from, to: to).due;
    expect(due(0), ['show:5']);
    expect(due(4).length, 31);
    expect(due(4), isNot(contains('show:6')));
  });

  UpcomingItem episode(int show, int number, DateTime date) => UpcomingItem(
    tmdbId: show, showName: 'Show $show', episodeName: 'Part $number',
    season: 1, episode: number, airDate: date,
  );

  test('releases group by show and day and skip watched episodes', () {
    final old = DateTime(2026, 12, 20), today = DateTime(2026, 12, 25);
    final groups = releaseGroups(
      [
        episode(1, 1, old),
        for (final n in [3, 1, 2]) episode(2, n, today),
        episode(3, 1, today),
      ],
      [
        for (final (id, number) in [(2, 1), (3, 1)])
          WatchHistoryItem(
            tmdbId: id, mediaType: MediaType.show, completion: 1,
            updatedAt: today,
            episodes: [EpisodeProgress(season: 1, episode: number, completion: 1)],
          ),
      ],
    );
    expect(groups.map((g) => g.map((e) => (e.tmdbId, e.episode)).toList()), [
      [(2, 2), (2, 3)],
      [(1, 1)],
    ]);
  });

  testWidgets('bell shows last week’s releases without your own activity', (
    tester,
  ) async {
    final now = DateTime.now();
    final aired = DateTime(now.year, now.month, now.day - 3)
        .toIso8601String().split('T').first;
    final dio = BackendApi.dio = Dio()
      ..httpClientAdapter = (RecordingAdapter()
        ..respond = (request) {
          final path = request.path;
          if (path.endsWith('/versions')) return jsonBody({}, status: 404);
          if (path.endsWith('/tmdb/proxy')) {
            final last = {
              'air_date': aired, 'season_number': 1, 'episode_number': 4,
              'name': 'The Return',
            };
            return jsonBody(
              (request.queryParameters['url'] as String).contains('/season/')
                  ? {'episodes': [last]}
                  : {'name': 'Example', 'status': 'Returning Series',
                      'last_episode_to_air': last},
            );
          }
          return jsonBody({
            'result': [
              if (path.contains('/track/library/'))
                {'tmdb_id': 42, 'media_type': 'show', 'watchlisted': true},
              if (path.contains('/social/notifications/'))
                {'id': 1, 'kind': 'watchlist_added', 'created_at': 3000,
                  'tmdb_id': 42, 'media_type': 'show'},
            ],
          });
        });
    BackendApi.authState.setLoggedIn({'id': 'account'});
    BackendApi.authState.setProfile(
      Profile(id: 'bell', userId: 'account', name: 'Viewer', createdAt: ''),
    );
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const NotificationsButton(desktop: true)),
      GoRoute(path: '/player', builder: (_, state) => Text('playing ${state.uri.query}',
        textDirection: TextDirection.ltr)),
    ]);
    addTearDown(() {
      router.dispose();
      dio.close();
      BackendApi.authState.setLoggedIn(null);
    });
    await tester.pumpWidget(ShadcnApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.byType(NotificationsButton));
    await tester.pumpAndSettle();
    expect(find.text('Example'), findsOneWidget);
    expect(find.text('S1 E4 · The Return · 3 days ago'), findsOneWidget);
    expect(find.textContaining('watchlist'), findsNothing);
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    expect(find.text('playing media=42&s=1&e=4'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
