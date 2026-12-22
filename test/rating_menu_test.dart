import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/app/petal_app.dart';
import 'package:petal/models/library/title_rating.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/widgets/overview/library_actions.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets('choose Love directly, cancel changes and clear a rating', (
    tester,
  ) async {
    final adapter = RecordingAdapter();
    BackendApi.dio = Dio()..httpClientAdapter = adapter;
    BackendApi.authState.setLoggedIn({'id': 'viewer'});
    BackendApi.authState.setProfile(
      Profile(id: 'p', userId: 'viewer', name: 'Test', createdAt: ''),
    );
    await tester.pumpWidget(
      ShadcnApp(
        navigatorKey: PetalApp.rootNavigatorKey,
        home: const Center(
          child: LibraryActions(
            tmdbId: 42,
            mediaType: MediaType.movie,
            title: 'Arrival',
          ),
        ),
      ),
    );
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.byIcon(LucideIcons.thumbsUp));
    expect(find.text('Clear rating'), findsNothing);
    expect(find.text('Like'), findsOneWidget);
    await tap(find.text('Love'));
    expect(UserLibrary.ratingFor(42, MediaType.movie), TitleRating.love);
    await tap(find.byIcon(LucideIcons.heart));
    await tap(find.text('Cancel'));
    expect(UserLibrary.ratingFor(42, MediaType.movie), TitleRating.love);
    await tap(find.byIcon(LucideIcons.heart));
    await tap(find.text('Clear rating'));
    expect(UserLibrary.ratingFor(42, MediaType.movie), TitleRating.none);
    expect(adapter.requests.map((request) => request.data['rating']), [
      'love',
      'none',
    ]);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  }, variant: const TargetPlatformVariant({TargetPlatform.iOS}));
}
