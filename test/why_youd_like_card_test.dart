import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/widgets/overview/why_youd_like_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

void main() {
  testWidgets('insights are on demand, cached, and scoped to the profile', (
    tester,
  ) async {
    final adapter = RecordingAdapter()
      ..respond = (request) {
        expect(request.method, 'POST');
        expect(request.uri.path, '/media-insights/why-youd-like');
        if (request.data['profile_id'] == 'secondary') {
          return jsonBody({
            'success': true,
            'result': {'reason': null},
          });
        }
        expect(request.data, {
          'profile_id': 'primary',
          'media_type': 'show',
          'tmdb_id': 42,
        });
        return jsonBody({
          'success': true,
          'result': {
            'reason': {
              'genres': ['Sci-Fi'],
              'title': 'A favorite',
              'rating': 'love',
            },
          },
        });
      };
    final dio = BackendApi.dio = Dio()..httpClientAdapter = adapter;
    final auth = BackendApi.authState;
    auth.setLoggedIn({'id': 'viewer'});
    Profile profile(String id) =>
        Profile(id: id, userId: 'viewer', name: id, createdAt: '');
    auth.setProfile(profile('primary'));
    addTearDown(() {
      auth.setLoggedIn(null);
      dio.close();
    });
    Widget app(Widget child) => ShadcnApp(home: Center(child: child));
    const card = WhyYoudLikeCard(tmdbId: 42, type: MediaType.show);
    await tester.pumpWidget(app(card));
    expect(adapter.requests, isEmpty);
    expect(find.textContaining('Looks for shared genres'), findsOneWidget);
    await tester.tap(find.text('Find out why'));
    await tester.pumpAndSettle();
    expect(adapter.requests, hasLength(1));
    final reason = find.text(
      'It shares Sci-Fi with A favorite, which you loved.',
    );
    expect(reason, findsOneWidget);
    expect(find.text('Based on your likes'), findsOneWidget);

    auth.setProfile(profile('secondary'));
    await tester.pump();
    expect(reason, findsNothing);
    expect(find.text('Find out why'), findsOneWidget);
    await tester.tap(find.text('Find out why'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No strong genre match yet'), findsOneWidget);
    expect(reason, findsNothing);

    auth.setProfile(profile('primary'));
    await tester.pump();
    expect(reason, findsOneWidget);
    expect(adapter.requests, hasLength(2));

    auth.setLoggedIn(null);
    await tester.pump();
    expect(find.text('Why you’d like it'), findsNothing);
  });
}
