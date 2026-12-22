import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/models/watch_history/episode_progress.dart';
import 'package:petal/models/watch_history/watch_history_item.dart';
import 'package:petal/models/watch_history/watch_stats_snapshot.dart';
import 'package:petal/widgets/overview/title_comments.dart';
import 'package:petal/widgets/watch_calendar.dart';
import 'package:petal/widgets/watch_meta_overlay.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

Widget app(Widget child) => glass.LiquidGlassWidgets.wrap(
  theme: glass.GlassThemeData.simple(quality: glass.GlassQuality.minimal),
  child: ShadcnApp(
    localizationsDelegates: const [ios.DefaultCupertinoLocalizations.delegate],
    home: Scaffold(
      child: Center(child: SizedBox(width: 300, child: child)),
    ),
  ),
);

void main() {
  final day = DateTime(2026, 2, 2);
  final stats = WatchStatsSnapshot.fromHistory([
    WatchHistoryItem(
      tmdbId: 42,
      mediaType: MediaType.movie,
      completion: 1,
      updatedAt: day,
      watchedAt: day,
    ),
    WatchHistoryItem(
      tmdbId: 42,
      mediaType: MediaType.show,
      completion: 1,
      updatedAt: day,
      episodes: [
        EpisodeProgress(season: 1, episode: 1, completion: 1, watches: [day]),
      ],
    ),
  ], month: day);

  testWidgets(
    'calendar counts movies and series with matching IDs separately',
    (tester) async {
      expect(stats.movies, 1);
      expect(stats.shows, 1);
      DateTime? selected;
      await tester.pumpWidget(
        app(
          WatchCalendar(
            stats: stats,
            onDaySelected: (value) => selected = value,
          ),
        ),
      );
      await tester.tap(find.bySemanticsLabel('February 2, 2026, 2 plays'));
      expect(selected, day);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('continued playback announces the actual progress', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        const WatchMetaOverlay(
          playback: true,
          episodeLabel: 'S1 · E4',
          durationLabel: '41m',
          remainingLabel: '12m left',
          progress: .04,
        ),
      ),
    );
    expect(find.bySemanticsLabel('Watch progress'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Watch progress')).value,
      '4%',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'failed comment loads can retry and failed posts preserve drafts',
    (tester) async {
      var fail = true;
      BackendApi.authState.setProfile(
        Profile(id: 'me', userId: 'reader', name: 'Reader', createdAt: ''),
      );
      addTearDown(() => BackendApi.authState.setLoggedIn(null));
      BackendApi.dio = Dio()
        ..httpClientAdapter = (RecordingAdapter()
          ..respond = (request) => fail || request.method == 'POST'
              ? jsonBody({}, status: 503)
              : jsonBody({'result': []}));
      await tester.pumpWidget(
        app(const TitleComments(mediaType: 'movie', tmdbId: 42)),
      );
      await tester.pumpAndSettle();
      expect(find.text('No comments yet'), findsNothing);
      fail = false;
      await tester.tap(find.text('Retry loading comments'));
      await tester.pumpAndSettle();
      expect(find.text('No comments yet'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'My draft');
      await tester.pump();
      await tester.tap(find.text('Post'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Couldn’t post'), findsOneWidget);
      expect(find.text('My draft'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
