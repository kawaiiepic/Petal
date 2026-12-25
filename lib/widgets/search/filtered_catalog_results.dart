import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/api/petal_catalog.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/widgets/catalog/catalog_item_widget.dart';
import 'package:petal/widgets/media/poster_card_shelf.dart';
import 'package:petal/widgets/search/catalog_filter_dialog.dart';
import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/models/catalog_item.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class FilteredCatalogResults extends StatefulWidget {
  const FilteredCatalogResults({
    super.key,
    required this.query,
    required this.filters,
    required this.region,
  });
  final String query, region;
  final CatalogFilters filters;
  @override
  State<FilteredCatalogResults> createState() => _FilteredCatalogResultsState();
}

class _FilteredCatalogResultsState extends State<FilteredCatalogResults> {
  int _page = 1;
  late var _result = _load();
  Future<({List<CatalogItem> items, bool more})> _load() async {
    final page = _page,
        filters = widget.filters,
        region = widget.region,
        query = widget.query;
    final searching = query.isNotEmpty;
    final responses = await Future.wait([
      for (final source in searching ? ['multi'] : ['movie', 'tv'])
        TMDB.tmdbApi(
          Uri(
            path: searching ? '/search/multi' : '/discover/$source',
            queryParameters: {
              'page': '$page',
              'include_adult': 'false',
              if (searching) 'query': query,
              if (!searching) ...{
                'watch_region': region,
                if (filters.genre != null) 'with_genres': '${filters.genre}',
                if (filters.provider != null)
                  'with_watch_providers': '${filters.provider}',
              },
            },
          ).toString(),
        ),
    ]);
    final rows = <Map>[];
    var more = false;
    for (final (i, response) in responses.indexed) {
      final data = response.data;
      more |= page < 500 && page < (data['total_pages'] as int? ?? 1);
      for (final row in (data['results'] as List).whereType<Map>()) {
        final type = searching ? row['media_type'] : ['movie', 'tv'][i];
        if (!{'movie', 'tv'}.contains(type)) continue;
        if (searching &&
            filters.genre != null &&
            !(row['genre_ids'] as List? ?? []).contains(filters.genre))
          continue;
        rows.add({...row, 'media_type': type});
      }
    }
    if (searching && filters.provider != null) {
      final matches = await Future.wait(
        rows.map((row) async {
          final response = await TMDB.tmdbApi(
            '/${row['media_type']}/${row['id']}/watch/providers',
          );
          final offers = response.data['results']?[region] as Map?;
          return offers != null &&
              offers.values
                  .whereType<List>()
                  .expand((list) => list)
                  .whereType<Map>()
                  .any((offer) => offer['provider_id'] == filters.provider);
        }),
      );
      for (var i = rows.length - 1; i >= 0; i--) {
        if (!matches[i]) rows.removeAt(i);
      }
    }
    if (!searching)
      rows.sort(
        (a, b) => ((b['popularity'] as num?) ?? 0).compareTo(
          (a['popularity'] as num?) ?? 0,
        ),
      );
    return (
      items: [
        for (final row in rows)
          PetalCatalog.item(row, row['media_type'] as String),
      ],
      more: more,
    );
  }

  void _go(int page) => setState(() {
    _page = page;
    _result = _load();
  });
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _result,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done)
        return const Center(child: PetalActivityIndicator());
      if (snapshot.hasError)
        return Center(
          child: PetalButton.ghost(
            onPressed: () => _go(_page),
            child: const Text('Retry filtered titles'),
          ),
        );
      final result = snapshot.requireData;
      return CustomScrollView(
        scrollCacheExtent: PosterCardShelf.prefetch,
        key: ValueKey(_page),
        slivers: [
          if (result.items.isEmpty)
            const SliverToBoxAdapter(
              child: Center(child: Text('No matching titles on this page.')),
            ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverGrid.builder(
              gridDelegate: PosterGridDelegate(context),
              itemCount: result.items.length,
              itemBuilder: (_, i) =>
                  CatalogItemWidget(catalogItem: result.items[i]),
            ),
          ),
          SliverToBoxAdapter(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_page > 1)
                  PetalButton.ghost(
                    onPressed: () => _go(_page - 1),
                    child: const Text('Previous'),
                  ),
                if (result.more)
                  PetalButton.ghost(
                    onPressed: () => _go(_page + 1),
                    child: const Text('Next'),
                  ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(height: DockClearance.of(context)),
          ),
        ],
      );
    },
  );
}
