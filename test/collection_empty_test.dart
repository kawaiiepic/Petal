import 'package:petal/navigation/tv_layout.dart';
import 'package:sizer/sizer.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/models/library/collection_section.dart';
import 'package:petal/pages/collection_home_page.dart';
import 'package:petal/widgets/collection/library_poster_card.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    BackendApi.dio = Dio()..httpClientAdapter = RecordingAdapter();
  });
  setUp(() {
    UserLibrary.watchlist.value = {};
  });
  Future<void> open(WidgetTester tester, CollectionSection section) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: section.route,
      routes: [
        for (final s in CollectionSection.values)
          GoRoute(
            path: s.route,
            builder: (_, _) => CollectionHomePage(section: s),
          ),
        GoRoute(
          path: '/search',
          builder: (_, _) => const Text('Search destination'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      TvLayout(
        screenType: ScreenType.mobile,
        child: ShadcnApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('empty watchlist opens search', (tester) async {
    await open(tester, CollectionSection.watchlist);
    await tester.tap(find.text('Find a title'));
    await tester.pumpAndSettle();
    expect(find.text('Search destination'), findsOneWidget);
  });

  testWidgets('resume page links to saved titles and filtered list can reset', (
    tester,
  ) async {
    UserLibrary.watchlist.value = {'movie:10'};
    await open(tester, CollectionSection.watching);
    await tester.tap(find.text('Open watchlist'));
    await tester.pumpAndSettle();
    expect(find.byType(LibraryPosterCard), findsOneWidget);
    await tester.tap(find.text('TV Shows'));
    await tester.pumpAndSettle();
    expect(find.text('No TV shows here'), findsOneWidget);
    await tester.tap(find.text('Show all titles'));
    await tester.pumpAndSettle();
    expect(find.byType(LibraryPosterCard), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
