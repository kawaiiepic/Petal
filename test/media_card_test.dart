import 'package:dio/dio.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:petal/widgets/media/media_artwork.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/models/media_card_target.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/widgets/catalog/hoverable_item.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

import 'support/recording_adapter.dart';

Widget harness(Widget card) => ShadcnApp(
  home: Scaffold(child: SizedBox(width: 320, height: 180, child: card)),
);

List<MenuButton> menu(WidgetTester tester) => tester
    .widget<HoverableItem>(find.byType(HoverableItem))
    .contextItems!
    .whereType<MenuButton>()
    .toList();

void main() {
  final adapter = RecordingAdapter();
  setUpAll(() {
    BackendApi.dio = Dio()..httpClientAdapter = adapter;
  });
  setUp(() {
    TMDB.clearCache();
    adapter.requests.clear();
    adapter.respond = (_) => jsonBody({
      'id': 42,
      'images': {'logos': []},
    });
    UserLibrary.watchlist.value = {};
  });

  testWidgets('artwork decoding follows the card width and display density', (tester) async {
    Future<int?> width(double density) async {
      await tester.pumpWidget(harness(Center(
        child: MediaQuery(
          data: MediaQueryData(devicePixelRatio: density),
          child: const SizedBox(width: 135, height: 180, child: MediaCard()),
        ),
      )));
      return tester.widget<MediaArtwork>(find.byType(MediaArtwork)).cacheWidth;
    }

    expect(await width(1), 192);
    expect(await width(2), 320);
    expect(await width(6), 780);
  });

  testWidgets('titled artwork replaces the separate title until it fails', (tester) async {
    Widget card(int id) => harness(MediaCard(
      key: ValueKey(id),
      imageUrl: 'https://image.tmdb.org/t/p/w780/clean.jpg',
      label: 'Separate title',
      orientation: Orientation.landscape,
      titleBottom: 36,
      titledArtwork: true,
      showPlatform: false,
      target: MediaCardTarget(tmdbId: id, type: MediaType.movie),
    ));
    Finder titled() => find.byWidgetPredicate((widget) =>
        widget is CachedNetworkImage && widget.imageUrl.contains('titled.jpg'));

    adapter.respond = (_) => jsonBody({
      'logos': [],
      'backdrops': [
        {'file_path': '/titled.jpg', 'iso_639_1': 'en'},
      ],
    });
    await tester.pumpWidget(card(42));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    expect(titled(), findsOneWidget);
    expect(find.text('Separate title'), findsNothing);

    tester.widget<CachedNetworkImage>(titled()).errorListener!(Exception('missing'));
    await tester.pump();
    await tester.pump();
    expect(titled(), findsNothing);
    expect(find.text('Separate title'), findsOneWidget);

    adapter.respond = (_) => jsonBody({
      'logos': [],
      'backdrops': [
        {'file_path': '/titled.jpg', 'iso_639_1': null},
      ],
    });
    await tester.pumpWidget(card(43));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    expect(titled(), findsNothing);
    expect(find.text('Separate title'), findsOneWidget);
  });

  testWidgets('covers show their title only when artwork is unavailable', (tester) async {
    const title = 'A title with no cover';
    await tester.pumpWidget(harness(const MediaCard(showTitleOnArtworkError: true, label: title, isLoading: true)));
    expect(find.text(title), findsNothing);
    await tester.pumpWidget(harness(const MediaCard(showTitleOnArtworkError: true, label: title)));
    expect(find.text(title), findsOneWidget);

    // Exercise the image loader's failure callback without depending on external HTTP.
    await tester.pumpWidget(harness(Builder(builder: (context) {
      final image = const MediaArtwork(imageUrl: 'https://example.org/cover.jpg',
          fallbackTitle: title).build(context) as CachedNetworkImage;
      return image.errorWidget!(context, image.imageUrl, StateError('Cover unavailable'));
    })));
    expect(find.text(title), findsOneWidget);
  });

  testWidgets(
    'shared defaults and shelf extras coexist; watchlist label stays current',
    (tester) async {
      var customActions = 0;
      await tester.pumpWidget(
        harness(
          MediaCard(
            image: const ColoredBox(color: Colors.pink),
            target: const MediaCardTarget(tmdbId: 42, type: MediaType.movie),
            extraContextItems: [
              MenuButton(
                child: const Text('Shelf action'),
                onPressed: (_) => customActions++,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      List<String?> labels() =>
          menu(tester).map((item) => (item.child as Text).data).toList();
      expect(
        labels(),
        containsAll([
          'Play',
          'Select Source',
          'More Info',
          'Add to Watchlist',
          'Mark as Watched',
          'Rate',
          'Shelf action',
        ]),
      );
      menu(tester).last.onPressed!(tester.element(find.byType(MediaCard)));
      expect(customActions, 1);
      final originalTile = tester.widget<HoverableItem>(find.byType(HoverableItem));
      UserLibrary.watchlist.value = {'movie:7'};
      await tester.pump();
      expect(tester.widget<HoverableItem>(find.byType(HoverableItem)), same(originalTile));
      UserLibrary.watchlist.value = {'movie:42'};
      await tester.pumpAndSettle();
      expect(labels(), contains('Remove from Watchlist'));
      expect(labels(), isNot(contains('Add to Watchlist')));
      expect(adapter.requests, isEmpty);
    },
  );

  testWidgets('shelf can explicitly opt out of default menu actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(
        MediaCard(
          image: const ColoredBox(color: Colors.pink),
          target: const MediaCardTarget(tmdbId: 42, type: MediaType.movie),
          showDefaultContextMenu: false,
          extraContextItems: [MenuButton(child: const Text('Only this shelf'))],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(menu(tester).length, 1);
    expect((menu(tester).single.child as Text).data, 'Only this shelf');
  });

  testWidgets('only landscape artwork loads logos; missing artwork is safe', (
    tester,
  ) async {
    Widget card(Orientation orientation) => harness(
      MediaCard(
        orientation: orientation,
        image: const ColoredBox(color: Colors.pink),
        target: const MediaCardTarget(tmdbId: 42, type: MediaType.show),
      ),
    );
    await tester.pumpWidget(card(Orientation.portrait));
    await tester.pumpAndSettle();
    expect(adapter.requests, isEmpty);
    await tester.pumpWidget(card(Orientation.landscape));
    await tester.pumpAndSettle();
    expect(adapter.requests.length, 1);
    await tester.pumpWidget(card(Orientation.landscape));
    await tester.pumpAndSettle();
    expect(adapter.requests.length, 1);
    expect(tester.takeException(), isNull);
  });
}
