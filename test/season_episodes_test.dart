import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/models/tmdb/tmdb_season.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/overview/episode_portrait_card.dart';
import 'package:petal/widgets/overview/season_dropdown.dart';
import 'package:petal/widgets/overview/season_episodes.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

TmdbSeason season(int number, int count) => TmdbSeason.fromJson({
  '_id': 'season$number',
  'season_number': number,
  'name': 'Season $number',
  'episodes': [
    for (var i = 1; i <= count; i++)
      {
        'id': i,
        'season_number': number,
        'episode_number': i,
        'name': i == count ? 'Finale' : 'Part $i',
      },
  ],
});

Widget app(Widget child, {TargetPlatform platform = TargetPlatform.linux}) =>
    glass.LiquidGlassWidgets.wrap(
      theme: glass.GlassThemeData.simple(quality: glass.GlassQuality.minimal),
      child: ShadcnApp(
        theme: const ThemeData().copyWith(platform: () => platform),
        home: SingleChildScrollView(child: child),
      ),
    );

void main() {
  for (final width in [320.0, 1100.0]) {
    testWidgets('season row filters by exact number and title at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 700);
      addTearDown(tester.view.reset);
      int? selected;
      final show = TmdbShow.fromJson({
        'id': 1,
        'seasons': [
          {'id': 1, 'season_number': 1, 'episode_count': 12},
          {'id': 2, 'season_number': 2, 'episode_count': 1},
        ],
      });
      await tester.pumpWidget(
        app(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SeasonDropdown(
                tvShow: show,
                selectedSeason: show.seasons.first,
                onSeasonChanged: (season) => selected = season.seasonNumber,
              ),
              SeasonEpisodes(
                tmdbId: 1,
                season: Future.value(season(1, 12)),
                onRetry: () {},
              ),
            ],
          ),
          platform: width < 600 ? TargetPlatform.iOS : TargetPlatform.linux,
        ),
      );
      await tester.pump();
      expect(find.text('Season 1 · 12 episodes'), findsOneWidget);
      await tester.tap(find.text('Season 1 · 12 episodes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Season 2 · 1 episode'));
      await tester.pumpAndSettle();
      expect(selected, 2);
      final field = find.byType(EditableText);
      final cards = find.byType(EpisodePortraitCard);
      await tester.enterText(field, '1');
      await tester.pump();
      expect(
        tester.widget<EpisodePortraitCard>(cards).episode.episodeNumber,
        1,
      );
      await tester.enterText(field, ' fiNaL ');
      await tester.pump();
      expect(
        tester.widget<EpisodePortraitCard>(cards).episode.episodeNumber,
        12,
      );
      await tester.enterText(field, '999');
      await tester.pump();
      expect(cards, findsNothing);
      expect(find.text('No matching episodes in this season.'), findsOneWidget);
      await tester.enterText(field, '');
      await tester.pump();
      expect(cards, findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('switching seasons hides stale cards and exposes a local retry', (
    tester,
  ) async {
    final next = Completer<TmdbSeason>();
    var retries = 0;
    Widget row(Future<TmdbSeason> future) => app(
      SeasonEpisodes(tmdbId: 1, season: future, onRetry: () => retries++),
    );
    await tester.pumpWidget(row(Future.value(season(1, 1))));
    await tester.pump();
    expect(find.byType(EpisodePortraitCard), findsOneWidget);
    await tester.pumpWidget(row(next.future));
    expect(find.byType(EpisodePortraitCard), findsNothing);
    expect(find.byType(PetalActivityIndicator), findsOneWidget);
    next.completeError(StateError('offline'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Retry episodes'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(retries, 1);
    await tester.pumpWidget(row(Future.value(season(2, 0))));
    await tester.pump();
    expect(
      find.text('No episodes have been listed for this season yet.'),
      findsOneWidget,
    );
  });
}
