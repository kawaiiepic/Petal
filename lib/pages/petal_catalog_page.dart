import 'package:petal/widgets/media/poster_card_shelf.dart';
import 'package:petal/widgets/media/title_poster.dart';
import 'package:petal/widgets/ios/petal_filters.dart';
import 'package:petal/widgets/ios/petal_status.dart';
import 'package:petal/api/petal_catalog.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

typedef _CatalogPage = ({List<Map> rows, Map<String, int> pages});

class PetalCatalogPage extends StatefulWidget {
  const PetalCatalogPage({
    super.key,
    this.providerId,
    this.providerName,
    this.initialType,
  });
  final String? initialType, providerName;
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
  late int? _provider = widget.providerId;
  late String? _providerLabel = widget.providerName;
  final _scroll = ScrollController();
  void _top() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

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
    _scroll.dispose();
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
      _provider = widget.providerId;
      _providerLabel = widget.providerName;
      _genre = null;
      _refresh();
    }
  }

  void _refresh({int page = 1}) {
    _top();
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
        if (_provider != null) 'with_watch_providers': '$_provider',
      },
    );
    final data = (await TMDB.tmdbApi(path.toString())).data;
    return (
      type: type,
      pages: data['total_pages'] as int,
      rows: [
        for (final row in (data['results'] as List).whereType<Map>())
          if (row['id'] is int && (row['id'] as int) > 0)
            {...row, 'media_type': type},
      ],
    );
  }

  Future<List<MapEntry<int, String>>> _loadChoices(bool genre) async {
    final lists = await Future.wait([
      for (final type in _types) PetalCatalog.choices(type, genre, _region!),
    ]);
    return {for (final list in lists) ...list}.entries.toList()
      ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
  }

  void _choose(bool genre) => setState(() {
    _top();
    _search.clear();
    _query = '';
    _choosingGenre = genre;
    _choices = _loadChoices(genre);
  });

  void _select(MapEntry<int, String>? choice) {
    FocusScope.of(context).unfocus();
    setState(() {
      if (_choosingGenre == true) {
        _genre = choice;
      } else {
        _provider = choice?.key;
        _providerLabel = choice?.value;
      }
      _refresh();
    });
  }

  Widget _options(bool genre) => FutureBuilder<List<MapEntry<int, String>>>(
    future: _choices,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done)
        return const SliverToBoxAdapter(
          child: Center(child: PetalActivityIndicator()),
        );
      if (snapshot.hasError)
        return SliverToBoxAdapter(
          child: PetalStatus(
            icon: LucideIcons.wifiOff,
            title: 'Filters unavailable',
            action: PetalButton.secondary(
              onPressed: () => _choose(genre),
              child: const Text('Retry filters'),
            ),
          ),
        );
      final matches = snapshot.requireData
          .where((e) => e.value.toLowerCase().contains(_query))
          .toList();
      final selected = genre ? _genre?.key : _provider;
      if (matches.isEmpty && _query.isNotEmpty)
        return SliverToBoxAdapter(
          child: PetalStatus(
            icon: LucideIcons.search,
            title: 'No matches',
            action: PetalButton.secondary(
              onPressed: () => setState(() {
                _query = '';
                _search.clear();
              }),
              child: const Text('Clear search'),
            ),
          ),
        );
      return SliverList.builder(
        itemCount: matches.length + 1,
        itemBuilder: (context, i) {
          final entry = i == 0 ? null : matches[i - 1];
          final active = entry?.key == selected;
          final colors = Theme.of(context).colorScheme;
          return Semantics(
            selected: active,
            child: PetalButton.ghost(
              alignment: Alignment.centerLeft,
              onPressed: () => _select(entry),
              trailing: active
                  ? Icon(LucideIcons.check, size: 18, color: colors.primary)
                  : null,
              child: Text(
                entry?.value ?? (genre ? 'All genres' : 'All services'),
                style: TextStyle(
                  color: active ? colors.primary : colors.foreground,
                  fontSize: 16,
                ),
              ),
            ),
          );
        },
      );
    },
  );

  Widget _poster(Map row) {
    final movie = row['media_type'] == 'movie';
    final year = DateTime.tryParse(
      (row['release_date'] ?? row['first_air_date'] ?? '').toString(),
    )?.year;
    return TitlePoster(
      key: ValueKey((row['media_type'], row['id'])),
      id: (row['id'] as num).toInt(),
      type: movie ? MediaType.movie : MediaType.show,
      title: (row['title'] ?? row['name'] ?? '').toString(),
      year: year,
      posterPath: row['poster_path'] as String?,
    );
  }

  Widget _results() => FutureBuilder<_CatalogPage>(
    future: _titles,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done)
        return const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: PetalActivityIndicator()),
          ),
        );
      if (snapshot.hasError)
        return SliverToBoxAdapter(
          child: PetalStatus(
            icon: LucideIcons.wifiOff,
            title: 'Couldn’t load titles',
            action: PetalButton.secondary(
              onPressed: () => setState(() => _refresh(page: _page)),
              child: const Text('Retry catalog'),
            ),
          ),
        );
      final data = snapshot.requireData;
      final more =
          data.rows.isNotEmpty &&
          _page < 500 &&
          data.pages.values.any((total) => total > _page);
      return SliverMainAxisGroup(
        slivers: [
          if (data.rows.isEmpty)
            SliverToBoxAdapter(
              child: PetalStatus(
                icon: LucideIcons.film,
                title: 'No titles match these filters.',
                action: _genre == null && _provider == null
                    ? null
                    : PetalButton.secondary(
                        onPressed: () => setState(() {
                          _genre = null;
                          _provider = null;
                          _providerLabel = null;
                          _refresh();
                        }),
                        child: const Text('Clear filters'),
                      ),
              ),
            )
          else
            SliverGrid.builder(
              gridDelegate: PosterGridDelegate(
                context,
                captions: true,
                fillWidth: true,
              ),
              itemCount: data.rows.length,
              itemBuilder: (_, index) => _poster(data.rows[index]),
            ),
          if (_page > 1 || more)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    if (_page > 1)
                      PetalButton.outline(
                        onPressed: () =>
                            setState(() => _refresh(page: _page - 1)),
                        child: const Text('Previous'),
                      ),
                    Text('Page $_page', style: const TextStyle(fontSize: 15)),
                    if (more)
                      PetalButton.primary(
                        onPressed: () => setState(() {
                          _pagesPerType.addAll(data.pages);
                          _refresh(page: _page + 1);
                        }),
                        child: const Text('Next'),
                      ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final genre = _choosingGenre;
    return Scaffold(
      headers: [
        PetalNavigationBar(
          title: Text(
            genre == null
                ? 'Browse movies and TV'
                : genre
                ? 'Genres'
                : 'Streaming services',
          ),
        ),
      ],
      child: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            if (genre != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  spacing: 6,
                  children: [
                    Expanded(
                      child: PetalTextField(
                        controller: _search,
                        key: ValueKey(genre),
                        placeholder: Text(
                          genre ? 'Search genres' : 'Search providers',
                        ),
                        onChanged: (value) => setState(() {
                          _top();
                          _query = value.trim().toLowerCase();
                        }),
                      ),
                    ),
                    PetalButton.text(
                      onPressed: () => setState(() {
                        _top();
                        _choosingGenre = null;
                      }),
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: CustomScrollView(
                scrollCacheExtent: PosterCardShelf.prefetch,
                controller: _scroll,
                slivers: [
                  if (genre == null)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 10,
                          children: [
                            PetalFilters<String>(
                              options: const {
                                'all': 'All',
                                'movie': 'Movies',
                                'tv': 'TV shows',
                              },
                              value: _type,
                              onChanged: (type) => setState(() {
                                _type = type;
                                _genre = null;
                                _refresh();
                              }),
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                PetalButton.outline(
                                  onPressed: () => _choose(true),
                                  trailing: const Icon(
                                    LucideIcons.chevronDown,
                                    size: 14,
                                  ),
                                  child: Text(_genre?.value ?? 'All genres'),
                                ),
                                PetalButton.outline(
                                  onPressed: () => _choose(false),
                                  trailing: const Icon(
                                    LucideIcons.chevronDown,
                                    size: 14,
                                  ),
                                  child: Text(
                                    _providerLabel ??
                                        (_provider == null
                                            ? 'All services · $_region'
                                            : 'Streaming service'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      16,
                      16,
                      DockClearance.of(context) + 24,
                    ),
                    sliver: genre == null ? _results() : _options(genre),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
