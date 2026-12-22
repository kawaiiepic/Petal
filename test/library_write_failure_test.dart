import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/app/petal_app.dart';
import 'package:petal/models/library/title_rating.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/profile.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets(
    'failed saves restore the previous library state and report failure',
    (tester) async {
      final adapter = RecordingAdapter()
        ..respond = (_) => jsonBody({}, status: 503);
      BackendApi.dio = Dio()..httpClientAdapter = adapter;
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
}
