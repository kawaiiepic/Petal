import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/models/library/title_rating.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/models/watch_history/watch_history_item.dart';
import 'package:petal/utils/taste_match.dart';
import 'package:petal/widgets/overview/title_affinity.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

void main() {
  const target = TasteTitle(
    key: (MediaType.show, 42),
    name: 'New series',
    genres: {18: 'Drama', 9648: 'Mystery'},
    cast: {5: 'Sam Lee'},
    creators: {7: 'T. Hill'},
  );
  const favorite = TasteTitle(
    key: (MediaType.show, 43),
    name: 'Favorite',
    genres: {18: 'Drama', 9648: 'Mystery'},
    creators: {7: 'T. Hill'},
  );
  const second = TasteTitle(
    key: (MediaType.movie, 42),
    name: 'Other',
    genres: {9648: 'Mystery'},
    cast: {5: 'Sam Lee'},
  );

  test('ratings, repeated genres and shared talent drive an explainable percentage', () {
    int score(TitleRating rating) =>
        TasteMatch.compare(target, [(favorite, rating)])!.percent;
    expect(score(TitleRating.love), greaterThan(score(TitleRating.like)));
    expect(score(TitleRating.like), greaterThan(score(TitleRating.none)));
    final result = TasteMatch.compare(target, [
      (favorite, TitleRating.love),
      (second, TitleRating.like),
    ])!;
    expect(result.percent, inInclusiveRange(score(TitleRating.love) + 1, 100));
    expect(result.explanation, contains('T. Hill'));
    expect(result.explanation, contains('Sam Lee'));
    expect(result.explanation, contains('loved Favorite'));
    expect(result.explanation, contains('liked Other'));
    expect(
      TasteMatch.compare(target, [
        (favorite, TitleRating.love),
        (favorite, TitleRating.love),
      ])!.percent,
      score(TitleRating.love),
    );
  });

  test('no self-match, no empty match and no percentage for drama alone', () {
    const weak = TasteTitle(
      key: (MediaType.movie, 3),
      name: 'Drama',
      genres: {18: 'Drama'},
    );
    expect(TasteMatch.compare(target, []), isNull);
    expect(
      TasteMatch.compare(target, [
        (target, TitleRating.love),
        (weak, TitleRating.love),
      ]),
      isNull,
    );
  });

  test('seeds exclude partial plays and the target, prioritize favorites and cap lookups', () {
    WatchHistoryItem movie(int id, double completion) => WatchHistoryItem(
      tmdbId: id,
      mediaType: MediaType.movie,
      completion: completion,
      updatedAt: DateTime(2026, 1, id),
    );
    final seeds = TasteMatch.seeds(
      target.key,
      [
        (key: target.key, rating: TitleRating.like),
        (key: favorite.key, rating: TitleRating.love),
      ],
      [movie(60, .4), for (var i = 1; i <= 12; i++) movie(i, 1)],
    );
    expect(seeds, hasLength(8));
    expect(seeds.first.key, favorite.key);
    expect(seeds[1].key, (MediaType.movie, 12));
    expect(seeds.map((s) => s.key), isNot(contains((MediaType.movie, 60))));
    expect(seeds.map((s) => s.key), isNot(contains(target.key)));
  });

  test('shared genres produce one explanation for two favorites', () {
    const a = TasteTitle(
      key: (MediaType.show, 81),
      name: 'North',
      genres: {9648: 'Mystery'},
    );
    const b = TasteTitle(
      key: (MediaType.show, 82),
      name: 'South',
      genres: {9648: 'Mystery'},
    );
    final result = TasteMatch.compare(target, [
      (a, TitleRating.love),
      (b, TitleRating.love),
    ])!;
    expect(result.explanation, contains('two other Mystery titles'));
    expect(result.explanation, contains('North'));
    expect(result.explanation, contains('South'));
    expect('Mystery'.allMatches(result.explanation), hasLength(1));
  });

  testWidgets(
    'insights appear inline, reuse metadata and disappear when the profile changes',
    (tester) async {
      final adapter = RecordingAdapter()
        ..respond = (request) {
          if (request.uri.queryParameters['url']!.startsWith('/movie/'))
            return jsonBody({}, status: 503);
          return jsonBody({
            'id': 43,
            'name': 'Favorite',
            'genres': [
              {'id': 9648, 'name': 'Mystery'},
            ],
          });
        };
      BackendApi.dio = Dio()..httpClientAdapter = adapter;
      final auth = BackendApi.authState;
      auth.setLoggedIn({'id': 'viewer'});
      Profile profile(String id) =>
          Profile(id: id, userId: 'viewer', name: id, createdAt: '');
      auth.setProfile(profile('primary'));
      UserLibrary.ratings.value = {
        'show:43': TitleRating.love,
        'movie:90': TitleRating.like,
      };
      await tester.pumpWidget(
        const ShadcnApp(
          home: Center(child: TitleAffinity(target: target)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('taste match'), findsOneWidget);
      expect(find.textContaining('loved Favorite'), findsOneWidget);
      expect(find.byType(Card), findsNothing);
      expect(find.text('Find out why'), findsNothing);
      expect(adapter.requests, hasLength(2));
      UserLibrary.ratings.value = {'show:43': TitleRating.like};
      await tester.pumpAndSettle();
      expect(find.textContaining('liked Favorite'), findsOneWidget);
      expect(adapter.requests, hasLength(2));
      UserLibrary.ratings.value = {};
      auth.setProfile(profile('other'));
      await tester.pumpAndSettle();
      expect(find.textContaining('taste match'), findsNothing);
      expect(tester.takeException(), isNull);
      auth.setLoggedIn(null);
    },
  );
}
