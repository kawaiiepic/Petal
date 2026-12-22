import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/watch_history/episode_progress.dart';
import 'package:petal/models/watch_history/watch_history_item.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/pages/watch_history_page.dart';
import 'package:petal/utils/history_timeline.dart';
import 'package:petal/widgets/library/history_dates.dart';
import 'package:petal/widgets/library/history_play_card.dart';
import 'package:petal/widgets/library/history_title_dialog.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sizer/sizer.dart';

import 'support/recording_adapter.dart';

void main() {
  final day = DateTime(2026, 1, 2);
  final show = WatchHistoryItem(
    tmdbId: 42,
    mediaType: MediaType.show,
    completion: 1,
    updatedAt: day,
    episodes: [
      EpisodeProgress(
        season: 1,
        episode: 1,
        completion: 1,
        watches: [
          DateTime(2026, 1, 1, 23, 55).toUtc(),
          DateTime(2026, 1, 2, 1, 5).toUtc(),
        ],
      ),
      EpisodeProgress(
        season: 1,
        episode: 2,
        completion: 1,
        watches: [DateTime(2026, 1, 2, 1, 35).toUtc()],
      ),
    ],
  );
  final movie = WatchHistoryItem(
    tmdbId: 42,
    mediaType: MediaType.movie,
    completion: 1,
    updatedAt: day,
    watches: [DateTime(2026, 1, 2, 1, 15), DateTime(2026, 1, 2, 0, 50)],
  );

  test(
    'local days keep replays, separate media types and order by last play',
    () {
      final days = historyByDay([movie, show]);
      expect(days.keys, [day, DateTime(2026, 1, 1)]);
      expect(days[day]!.length, 2);
      expect(days[day]!.first.map((play) => play.episode!.episode), [2, 1]);
      expect(days[day]!.last.map((play) => play.index), [0, 1]);
      expect(days.values.last.single.single.episode!.episode, 1);
      expect(historyByDay([movie, show], filter: MediaType.movie).keys, [day]);
    },
  );

  testWidgets('compact history expands plays, navigates, edits and filters', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    BackendApi.dio = Dio()
      ..httpClientAdapter = (RecordingAdapter()
        ..respond = (_) => jsonBody({
          'id': 42,
          'name': 'Example show',
          'title': 'Example movie',
        }));
    addTearDown(() => BackendCache.watchHistory.value = []);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(child: WatchHistoryPage()),
        ),
        GoRoute(
          path: '/episode',
          builder: (_, state) => Scaffold(child: Text(state.uri.toString())),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      TvLayout(
        screenType: ScreenType.mobile,
        child: ShadcnApp.router(
          localizationsDelegates: const [
            ios.DefaultCupertinoLocalizations.delegate,
          ],
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    BackendCache.watchHistory.value = [movie, show];
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(HistoryPlayCard), findsNWidgets(3));
    final context = tester.element(find.byType(WatchHistoryPage));
    expect(historyDayLabel(context, day, now: day), 'Today');
    expect(
      historyDayLabel(context, DateTime(2025, 12, 31), now: DateTime(2026)),
      'Yesterday',
    );
    expect(
      historyDayLabel(context, day, now: DateTime(2027)),
      contains('2026'),
    );
    expect(find.text('2 plays'), findsOneWidget);
    expect(find.textContaining('Latest · S1 · E2'), findsOneWidget);
    await tester.tap(find.text('2 episodes'));
    await tester.pumpAndSettle();
    expect(find.text('S1 · E2'), findsOneWidget);
    await tester.tap(find.text('S1 · E1').first);
    await tester.pumpAndSettle();
    expect(find.text('/episode?tmdb=42&s=1&e=1'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Movies'));
    await tester.pumpAndSettle();
    expect(find.byType(HistoryPlayCard), findsOneWidget);
    expect(find.text('Example movie'), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.pencil));
    await tester.pumpAndSettle();
    expect(find.byType(HistoryTitleDialog), findsOneWidget);
    expect(find.textContaining('Remove play'), findsNWidgets(2));
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    BackendCache.watchHistory.value = [show];
    await tester.pumpAndSettle();
    expect(find.text('No movies yet'), findsOneWidget);
    await tester.tap(find.text('Show all'));
    await tester.pumpAndSettle();
    expect(find.byType(HistoryPlayCard), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
