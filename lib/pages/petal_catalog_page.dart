import 'package:petal/api/petal_catalog.dart';
import 'package:petal/widgets/catalog/petal_catalog_shelf.dart';
import 'package:petal/widgets/media/poster_card_shelf.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/widgets/back_button.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class PetalCatalogPage extends StatefulWidget {
  const PetalCatalogPage({super.key, this.providerId, this.providerName, this.initialType = 'movie'});
  final String initialType;
  final int? providerId;
  final String? providerName;

  @override
  State<PetalCatalogPage> createState() => _PetalCatalogPageState();
}

class _PetalCatalogPageState extends State<PetalCatalogPage> {
  late String _type = widget.initialType == 'tv' ? 'tv' : 'movie';
  String? _region;
  int _page = 1;
  MapEntry<int, String>? _genre;
  MapEntry<int, String>? _provider;
  bool? _choosingGenre;
  String _query = '';
  Future<List<MapEntry<int, String>>>? _choices;
  late Future<Map<String, dynamic>> _titles;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final region = Localizations.maybeLocaleOf(context)?.countryCode ??
        View.of(context).platformDispatcher.locale.countryCode ?? 'US';
    if (_region != region) {
      _provider = _region == null && widget.providerId != null
          ? MapEntry(widget.providerId!, widget.providerName ?? 'Provider') : null;
      _region = region;
      _refresh();
    }
  }

  void _refresh({int page = 1}) {
    _choosingGenre = null;
    _page = page;
    final path = Uri(path: '/discover/$_type', queryParameters: {
      'watch_region': _region!,
      'page': '$_page',
      if (_genre != null) 'with_genres': '${_genre!.key}',
      if (_provider != null) 'with_watch_providers': '${_provider!.key}',
    });
    _titles = TMDB.tmdbApi(path.toString())
        .then((response) => Map<String, dynamic>.from(response.data as Map));
  }

  Future<List<MapEntry<int, String>>> _loadChoices(bool genre) async {
    final path = genre ? '/genre/$_type/list'
        : '/watch/providers/$_type?watch_region=$_region';
    final response = await TMDB.tmdbApi(path);
    final rows = response.data[genre ? 'genres' : 'results'] as List;
    return [
      for (final row in rows)
        MapEntry<int, String>(row[genre ? 'id' : 'provider_id'] as int,
            row[genre ? 'name' : 'provider_name'] as String),
    ];
  }

  void _choose(bool genre) => setState(() {
    _query = '';
    _choosingGenre = genre;
    _choices = _loadChoices(genre);
  });

  void _select(MapEntry<int, String>? choice) => setState(() {
    if (_choosingGenre!) {
      _genre = choice;
    } else {
      _provider = choice;
    }
    _refresh();
  });

  @override
  Widget build(BuildContext context) {
    final genre = _choosingGenre;
    return Scaffold(
      headers: [AppBar(title: const Text('Petal Catalog'), leading: [BackButton()])],
      child: ListView(padding: const EdgeInsets.all(16), children: [
        if (_provider == null && _genre == null && genre == null && _page == 1) ...[
          for (final feed in CatalogFeed.values) PetalCatalogShelf(feed: feed),
          const SizedBox(height: 16),
        ],
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final type in ['movie', 'tv'])
            PetalButton.outline(
              leading: type == _type ? const Icon(LucideIcons.check) : null,
              child: Text(type == 'movie' ? 'Movies' : 'TV shows'),
              onPressed: () => setState(() {
                _type = type;
                _genre = null;
                _refresh();
              }),
            ),
          PetalButton.outline(onPressed: () => _choose(true),
              child: Text(_genre?.value ?? 'All genres')),
          PetalButton.outline(onPressed: () => _choose(false),
              child: Text(_provider?.value ?? 'All providers ($_region)')),
        ]),
        const SizedBox(height: 16),
        if (genre != null) ...[
          PetalTextField(key: ValueKey(genre),
              placeholder: Text(genre ? 'Search genres' : 'Search providers'),
              onChanged: (value) => setState(() => _query = value.trim().toLowerCase())),
          FutureBuilder<List<MapEntry<int, String>>>(
            future: _choices,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) return const Center(child: PetalActivityIndicator());
              if (snapshot.hasError) return PetalButton.outline(onPressed: () => _choose(genre), child: const Text('Retry filters'));
              final matches = snapshot.requireData.where((e) => e.value.toLowerCase().contains(_query));
              return Wrap(spacing: 8, runSpacing: 8, children: [
                PetalButton.outline(onPressed: () => _select(null), child: Text(genre ? 'All genres' : 'All providers')),
                for (final choice in matches)
                  PetalButton.outline(onPressed: () => _select(choice), child: Text(choice.value)),
                if (matches.isEmpty) const Text('No matches'),
              ]);
            },
          ),
        ] else
          FutureBuilder<Map<String, dynamic>>(
            future: _titles,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) return const Center(child: PetalActivityIndicator());
              if (snapshot.hasError) return PetalButton.outline(onPressed: () => setState(() => _refresh(page: _page)), child: const Text('Retry catalog'));
              final data = snapshot.requireData;
              final rows = data['results'] as List;
              final size = PosterCardShelf.posterSize(context);
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (rows.isEmpty) const Text('No titles match these filters.'),
                Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final row in rows)
                    SizedBox.fromSize(
                      size: size,
                      child: MediaCard(
                        key: ValueKey('$_type-${row['id']}'),
                        imageUrl: row['poster_path'] == null ? null
                            : 'https://image.tmdb.org/t/p/w342${row['poster_path']}',
                        label: (row['title'] ?? row['name']) as String,
                        onTap: () => context.push('/${_type == 'movie' ? 'movie' : 'series'}?tmdb=${row['id']}'),
                      ),
                    ),
                ]),
                Wrap(spacing: 8, children: [
                  if (_page > 1) PetalButton.outline(onPressed: () => setState(() => _refresh(page: _page - 1)), child: const Text('Previous')),
                  if (_page < (data['total_pages'] as int) && _page < 500)
                    PetalButton.outline(onPressed: () => setState(() => _refresh(page: _page + 1)), child: const Text('Next')),
                ]),
              ]);
            },
          ),
      ]),
    );
  }
}
