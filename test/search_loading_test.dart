import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/pages/dashboard/search_results_page.dart';
import 'package:petal/widgets/home/featured_title.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

import 'support/recording_adapter.dart';

void main() {
  final adapter = RecordingAdapter();
  setUpAll(() => BackendApi.dio = Dio()..httpClientAdapter = adapter);

  testWidgets(
    'Search accepts input while addon and provider requests are pending',
    (tester) async {
      final pending = Completer<ResponseBody>();
      adapter.respond = (_) async {
        await pending.future;
        return jsonBody({'results': [], 'result': [], 'id': 329865});
      };
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const SizedBox.shrink()),
          GoRoute(
            path: '/search',
            builder: (_, state) =>
                SearchResultsPage(query: state.uri.queryParameters['q'] ?? ''),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        Sizer(
          builder: (_, _, screen) => TvLayout(
            screenType: screen,
            child: ShadcnApp.router(routerConfig: router),
          ),
        ),
      );
      router.go('/search');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.enterText(find.byType(EditableText), 'Arrival');
      expect(find.text('Arrival'), findsOneWidget);
      router.go('/');
      await tester.pump();
      pending.complete(jsonBody({'results': [], 'result': []}));
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpWidget(const SizedBox.shrink());
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 1));
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('All results shows retry when profile lookup fails', (
    tester,
  ) async {
    var profileAvailable = false;
    adapter.respond = (request) => request.path.endsWith('/social/profiles')
        ? jsonBody({'result': []}, status: profileAvailable ? 200 : 503)
        : jsonBody({'results': []});

    await tester.pumpWidget(
      Sizer(
        builder: (_, _, screen) => TvLayout(
          screenType: screen,
          child: const ShadcnApp(home: SearchResultsPage(query: 'No matches')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not complete search'), findsOneWidget);

    profileAvailable = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No results found'), findsOneWidget);
  });

  testWidgets('slow title artwork gets two seconds before falling back', (
    tester,
  ) async {
    final pending = Completer<ResponseBody>();
    adapter.respond = (_) async {
      await pending.future;
      return jsonBody({'results': [], 'result': [], 'id': 329865});
    };
    await tester.pumpWidget(
      const ShadcnApp(
        home: FeaturedTitle(
          logo: '',
          title: 'Arrival',
          tmdbId: 329865,
          type: MediaType.movie,
          style: TextStyle(),
        ),
      ),
    );
    expect(find.text('Arrival'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1999));
    expect(find.text('Arrival'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('Arrival'), findsOneWidget);
    pending.complete(jsonBody({'id': 329865}));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(find.text('Arrival'), findsOneWidget);
  });
}
