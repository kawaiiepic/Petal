import 'package:flutter_test/flutter_test.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/widgets/overview/overview_hero.dart';
import 'package:petal/widgets/overview/overview_details.dart';
import 'package:petal/widgets/overview/overview_hero_actions.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

void main() {
  test('missing or invalid movie dates stay unknown', () {
    for (final date in [null, '', 'unknown']) {
      final movie = TmdbMovie.fromJson({'release_date': date});
      expect(movie.releaseDate, isNull);
      expect(movie.runtime, isNull);
    }
    expect(
      TmdbMovie.fromJson({'release_date': '2024-02-29'}).releaseDate,
      DateTime(2024, 2, 29),
    );
  });
  testWidgets(
    'narrow title pages expand for large text and keep the match inline',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const title = 'The Disappearance of Eleanor Birch';
      var selected = false;
      await tester.pumpWidget(
        Sizer(
          builder: (context, orientation, type) => ShadcnApp(
            home: Scaffold(
              child: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 800),
                  padding: EdgeInsets.only(top: 54),
                  textScaler: TextScaler.linear(1.6),
                ),
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    const OverviewHero(
                      type: MediaType.movie,
                      id: null,
                      title: title,
                      genres: ['Drama'],
                      synopsis: 'The synopsis',
                      facts: ['2024'],
                      actions: OverviewHeroActions(
                        mediaType: MediaType.movie,
                        play: Text('Resume'),
                      ),
                    ),
                    OverviewDetails(
                      onSource: () => selected = true,
                      onDownload: () {},
                      affinity: const Text('75% taste match'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byIcon(LucideIcons.imageOff), findsNothing);
      expect(
        tester.getBottomLeft(find.text(title)).dy,
        lessThan(tester.getTopLeft(find.text('Resume')).dy),
      );
      expect(
        tester.getBottomLeft(find.text('Resume')).dy,
        lessThan(tester.getTopLeft(find.text('The synopsis')).dy),
      );
      expect(find.text('Movie · Drama'), findsOneWidget);
      expect(find.text('75% taste match'), findsOneWidget);
      await tester.tap(find.text('Source'));
      expect(selected, isTrue);
    },
  );
}
