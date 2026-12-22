import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/watch_history/episode_progress.dart';
import 'package:petal/models/watch_history/watch_history_item.dart';
import 'package:petal/models/watch_history/watch_stats_snapshot.dart';
import 'package:petal/pages/stats_page.dart';
import 'package:petal/widgets/watch_calendar.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'design_flows_test.dart' show app;

void main() {
  final morning = DateTime(2024, 2, 29, 9);
  final evening = DateTime(2024, 2, 29, 20);
  final history = [
    WatchHistoryItem(
      tmdbId: 42,
      mediaType: MediaType.show,
      completion: 1,
      updatedAt: evening,
      episodes: [
        EpisodeProgress(
          season: 2,
          episode: 3,
          completion: 1,
          watches: [morning, evening, DateTime(2024, 3, 1)],
        ),
      ],
    ),
  ];
  test('ongoing rewatches retain past plays and undated plays stay off the calendar', () {
    final stats = WatchStatsSnapshot.fromHistory([
      WatchHistoryItem(
        tmdbId: 7,
        mediaType: MediaType.movie,
        completion: .3,
        updatedAt: evening,
        watches: [morning],
      ),
      WatchHistoryItem(
        tmdbId: 8,
        mediaType: MediaType.movie,
        completion: 1,
        updatedAt: evening,
      ),
      WatchHistoryItem(
        tmdbId: 7,
        mediaType: MediaType.show,
        completion: .2,
        updatedAt: evening,
        episodes: [
          EpisodeProgress(
            season: 1,
            episode: 1,
            completion: .2,
            watches: [morning],
          ),
          EpisodeProgress(season: 1, episode: 2, completion: 1),
        ],
      ),
    ], month: morning);
    expect(stats.movies, 2);
    expect(stats.episodes, 2);
    expect(stats.plays, 4);
    expect(stats.moviesThisMonth, 1);
    expect(stats.episodesThisMonth, 1);
    expect(stats.activityByDay, {DateTime(2024, 2, 29): 2});
  });
  test('replays count as plays and only one distinct episode per month', () {
    final stats = WatchStatsSnapshot.fromHistory(history, month: morning);
    expect(stats.episodes, 1);
    expect(stats.episodesThisMonth, 1);
    expect(stats.plays, 3);
    final day = DateTime(2024, 2, 29);
    expect(stats.activityByDay[day], 2);
    expect(stats.titlesByDay[day]!.map((e) => e.at), [evening, morning]);
    expect(
      WatchStatsSnapshot.fromHistory(
        history,
        month: DateTime(2024, 3),
      ).episodesThisMonth,
      1,
    );
  });
  testWidgets(
    'swipe between months, stop at current month and select a leap day',
    (tester) async {
      final stats = WatchStatsSnapshot.fromHistory(history, month: morning);
      DateTime? month, selected;
      Widget calendar(WatchStatsSnapshot value) => app(
        WatchCalendar(
          stats: value,
          onMonthChanged: (m) => month = m,
          onDaySelected: (d) => selected = d,
        ),
      );
      await tester.pumpWidget(calendar(stats));
      await tester.tap(find.text('29'));
      expect(selected, DateTime(2024, 2, 29));
      await tester.fling(find.byType(WatchCalendar), const Offset(180, 0), 800);
      await tester.pumpAndSettle();
      expect(month, DateTime(2024, 1));
      month = null;
      await tester.pumpWidget(
        calendar(WatchStatsSnapshot.fromHistory(history)),
      );
      await tester.fling(
        find.byType(WatchCalendar),
        const Offset(-180, 0),
        800,
      );
      await tester.pumpAndSettle();
      expect(month, isNull);
    },
  );
  testWidgets(
    'an empty history offers discovery and large totals fit a narrow screen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 720);
      addTearDown(tester.view.reset);
      BackendCache.watchHistory.value = [];
      await tester.pumpWidget(app(const StatsPage()));
      await tester.pumpAndSettle();
      expect(find.text('Find something to watch'), findsOneWidget);
      expect(find.byType(WatchCalendar), findsNothing);
      BackendCache.watchHistory.value = List.generate(
        12345,
        (id) => WatchHistoryItem(
          tmdbId: id,
          mediaType: MediaType.movie,
          completion: 1,
          updatedAt: morning,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('12345 total plays'), findsOneWidget);
      expect(find.byType(WatchCalendar), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
