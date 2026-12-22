import 'package:petal/widgets/media/poster_card_shelf.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

typedef _CatalogPage = ({List<Map> rows, Map<String, int> pages});

class PetalCatalogPage extends StatefulWidget {
  const PetalCatalogPage({super.key, this.providerId, this.initialType});
  final String? initialType;
  final int? providerId;

  @override
  State<PetalCatalogPage> createState() => _PetalCatalogPageState();
}

class _PetalCatalogPageState extends State<PetalCatalogPage> {
  String get _initialType => switch (widget.initialType) {
    'movie' => 'movie',
    'tv' => 'tv',
    _ => widget.providerId == null ? 'movie' : 'all',
  };
  late String _type = _initialType;
  List<String> get _types => _type == 'all' ? ['movie', 'tv'] : [_type];
  final _pagesPerType = <String, int>{};
  String? _region;
  int _page = 1;
  MapEntry<int, String>? _genre;
  bool? _choosingGenre;
  String _query = '';
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<List<MapEntry<int, String>>>? _choices;
  late Future<_CatalogPage> _titles;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final region =
        Localizations.maybeLocaleOf(context)?.countryCode ??
        View.of(context).platformDispatcher.locale.countryCode ??
        'US';
    if (_region != region) {
      _region = region;
      _refresh();
    }
  }

  @override
  void didUpdateWidget(PetalCatalogPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.providerId != widget.providerId ||
        oldWidget.initialType != widget.initialType) {
      _type = _initialType;
      _genre = null;
      _refresh();
    }
  }

  void _refresh({int page = 1}) {
    _choosingGenre = null;
    _page = page;
    if (page == 1) _pagesPerType.clear();
    _titles = _loadPage(page);
  }

  Future<_CatalogPage> _loadPage(int page) async {
    final totals = Map.of(_pagesPerType);
    final batches = await Future.wait([
      for (final type in _types)
        if (page == 1 || page <= (totals[type] ?? 500)) _discover(type, page),
    ]);
    final results = <Map>[];
    for (final batch in batches) {
      totals[batch.type] = batch.pages;
      results.addAll(batch.rows);
    }
    results.sort(
      (a, b) => ((b['popularity'] as num?) ?? 0).compareTo(
        (a['popularity'] as num?) ?? 0,
      ),
    );
    return (rows: results, pages: totals);
  }

  Future<({String type, int pages, List<Map> rows})> _discover(
    String type,
    int page,
  ) async {
    final path = Uri(
      path: '/discover/$type',
      queryParameters: {
        'watch_region': _region!,
        'page': '$page',
        if (_genre != null) 'with_genres': '${_genre!.key}',
        if (widget.providerId != null)
          'with_watch_providers': '${widget.providerId}',
      },
    );
    final data = (await TMDB.tmdbApi(path.toString())).data;
    return (
      type: type,
      pages: data['total_pages'] as int,
      rows: [
        for (final row in data['results'] as List)
          {...row as Map, 'media_type': type},
      ],
    );
  }

  Future<List<MapEntry<int, String>>> _loadChoices(bool genre) async {
    final lists = await Future.wait([
      for (final type in _types)
        TMDB.tmdbApi(
          genre
              ? '/genre/$type/list'
              : '/watch/providers/$type?watch_region=$_region',
        ),
    ]);
    return {
      for (final response in lists)
        for (final row in response.data[genre ? 'genres' : 'results'] as List)
          row[genre ? 'id' : 'provider_id'] as int:
              row[genre ? 'name' : 'provider_name'] as String,
    }.entries.toList();
  }

  void _choose(bool genre) => setState(() {
    _search.clear();
    _query = '';
    _choosingGenre = genre;
    _choices = _loadChoices(genre);
  });

  void _select(MapEntry<int, String>? choice) {
    if (_choosingGenre == false && choice != null) {
      setState(() => _choosingGenre = null);
      context.push('/petal-catalog?provider=${choice.key}');
      return;
    }
    setState(() {
      if (_choosingGenre == true) _genre = choice;
      _refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final genre = _choosingGenre;
    return Scaffold(
      headers: [
        PetalNavigationBar(
          title: const Text('Browse movies and TV'),
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final type in [
                if (widget.providerId != null) 'all',
                'movie',
                'tv',
              ])
                PetalButton.outline(
                  leading: type == _type ? const Icon(LucideIcons.check) : null,
                  child: Text(
                    type == 'all'
                        ? 'All'
                        : type == 'movie'
                        ? 'Movies'
                        : 'TV shows',
                  ),
                  onPressed: () => setState(() {
                    _type = type;
                    _genre = null;
                    _refresh();
                  }),
                ),
              PetalButton.outline(
                onPressed: () => _choose(true),
                child: Text(_genre?.value ?? 'All genres'),
              ),
              if (widget.providerId == null)
                PetalButton.outline(
                  onPressed: () => _choose(false),
                  child: Text('All providers ($_region)'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (genre != null) ...[
            Row(
              children: [
                Expanded(
                  child: PetalTextField(
                    controller: _search,
                    key: ValueKey(genre),
                    placeholder: Text(
                      genre ? 'Search genres' : 'Search providers',
                    ),
                    onChanged: (value) =>
                        setState(() => _query = value.trim().toLowerCase()),
                  ),
                ),
                PetalButton.text(
                  onPressed: () => setState(() => _choosingGenre = null),
                  child: const Text('Cancel'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FutureBuilder<List<MapEntry<int, String>>>(
              future: _choices,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done)
                  return const Center(child: PetalActivityIndicator());
                if (snapshot.hasError)
                  return PetalButton.outline(
                    onPressed: () => _choose(genre),
                    child: const Text('Retry filters'),
                  );
                final matches = snapshot.requireData.where(
                  (e) => e.value.toLowerCase().contains(_query),
                );
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    PetalButton.outline(
                      onPressed: () => _select(null),
                      child: Text(genre ? 'All genres' : 'All providers'),
                    ),
                    for (final choice in matches)
                      PetalButton.outline(
                        onPressed: () => _select(choice),
                        child: Text(choice.value),
                      ),
                    if (matches.isEmpty) const Text('No matches'),
                  ],
                );
              },
            ),
          ] else
            FutureBuilder<_CatalogPage>(
              future: _titles,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done)
                  return const Center(child: PetalActivityIndicator());
                if (snapshot.hasError)
                  return PetalButton.outline(
                    onPressed: () => setState(() => _refresh(page: _page)),
                    child: const Text('Retry catalog'),
                  );
                final data = snapshot.requireData;
                final rows = data.rows;
                final pages = data.pages;
                final size = PosterCardShelf.posterSize(context);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (rows.isEmpty)
                      const Text('No titles match these filters.'),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final row in rows)
                          SizedBox.fromSize(
                            size: size,
                            child: MediaCard(
                              key: ValueKey(
                                '${row['media_type']}-${row['id']}',
                              ),
                              imageUrl: row['poster_path'] == null
                                  ? null
                                  : 'https://image.tmdb.org/t/p/w342${row['poster_path']}',
                              label: (row['title'] ?? row['name']) as String,
                              onTap: () => context.push(
                                '/${row['media_type'] == 'movie' ? 'movie' : 'series'}?tmdb=${row['id']}',
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        if (_page > 1)
                          PetalButton.outline(
                            onPressed: () =>
                                setState(() => _refresh(page: _page - 1)),
                            child: const Text('Previous'),
                          ),
                        if (_page > 1 || pages.values.any((total) => total > 1))
                          Text('Page $_page'),
                        if (_page < 500 &&
                            pages.values.any((total) => total > _page))
                          PetalButton.outline(
                            onPressed: () => setState(() {
                              _pagesPerType.addAll(pages);
                              _refresh(page: _page + 1);
                            }),
                            child: const Text('Next'),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
