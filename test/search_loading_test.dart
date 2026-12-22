import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/catalog_item.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/pages/dashboard/search_results_page.dart';
import 'package:petal/widgets/catalog/catalog_item_widget.dart';
import 'package:petal/widgets/home/featured_title.dart';
import 'package:petal/widgets/search/search_discovery.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

import 'support/recording_adapter.dart';

void main() {
  final adapter = RecordingAdapter();
  setUpAll(() => BackendApi.dio = Dio()..httpClientAdapter = adapter);

  test('sparse browsing mixes both types without duplicating genre entries', () {
    CatalogItem title(int i, String type) => CatalogItem.fromJson({
      'id': '$i', 'name': 'Title $i', 'type': type,
    });
    final movies = [for (var i = 0; i < 15; i++) title(i, 'movie')];
    final preview = discoveryPreview({
      'Movies': movies,
      'TV Shows': [title(100, 'series')],
      'Drama': movies,
    });
    expect(preview.map((item) => item.id), ['0', '100', for (var i = 1; i <= 10; i++) '$i']);
    expect(discoveryPreview({'Movies': movies.take(1).toList()}), [movies.first]);
  });

  test('category covers reserve scarce artwork and fall back gracefully', () {
    CatalogItem item(String poster) =>
        CatalogItem.fromJson({'id': poster, 'name': poster, 'poster': poster});
    final covers = categoryPosters({
      'Movies': [item(''), item('one'), item('two')],
      'Drama': [item('one')],
      'Crime': [item('one')],
      'Fantasy': [item('')],
    });
    expect(covers, {
      'Movies': 'two',
      'Drama': 'one',
      'Crime': 'one',
      'Fantasy': null,
    });
  });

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

  testWidgets('typing and clearing keep focus across discovery and results', (
    tester,
  ) async {
    adapter.respond = (_) =>
        jsonBody({'result': [], 'results': [], 'genres': []});
    final router = GoRouter(
      initialLocation: '/search',
      routes: [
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
    final field = find.byType(EditableText);
    await tester.enterText(field, 'Arrival');
    await tester.pump(const Duration(milliseconds: 349));
    expect(find.byType(SearchDiscovery), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(router.state.uri.queryParameters['q'], 'Arrival');
    expect(find.byType(SearchDiscovery), findsNothing);
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);

    await tester.enterText(field, '');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SearchDiscovery), findsOneWidget);
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('top matches appear once and remain available by type', (
    tester,
  ) async {
    adapter.respond = (request) {
      final path = request.queryParameters['url'] as String? ?? '';
      final movie = path.startsWith('/search/movie');
      return jsonBody({
        'result': [],
        'results': [
          if (movie || path.startsWith('/search/tv'))
            {'id': 21, 'name': movie ? 'Film' : 'Show'},
        ],
      });
    };
    await tester.pumpWidget(
      Sizer(
        builder: (_, _, screen) => TvLayout(
          screenType: screen,
          child: const ShadcnApp(home: SearchResultsPage(query: 'Two titles')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final cards = find.byType(CatalogItemWidget);
    expect(cards, findsNWidgets(2));
    await tester.tap(find.text('Movies').first);
    await tester.pumpAndSettle();
    expect(tester.widget<CatalogItemWidget>(cards).catalogItem?.name, 'Film');
  });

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

  testWidgets('title stays visible while slow artwork loads and times out', (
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
    expect(find.text('Arrival'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1999));
    expect(find.text('Arrival'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('Arrival'), findsOneWidget);
    pending.complete(jsonBody({'id': 329865}));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(find.text('Arrival'), findsOneWidget);
  });
}
