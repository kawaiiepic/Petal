import 'package:petal/widgets/media/poster_card_shelf.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/api_cache.dart';
import 'package:petal/models/catalog_item.dart';
import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/widgets/search/search_title_card.dart';
import 'package:petal/widgets/catalog/hoverable_item.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/ios/petal_status.dart';
import 'package:petal/widgets/media/media_artwork.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

/// Give narrower categories first choice so broad ones can use other artwork.
Map<String, String?> categoryPosters(Map<String, List<CatalogItem>> groups) {
  final categories = groups.entries.toList()
    ..sort((a, b) {
      final bySize = a.value.length.compareTo(b.value.length);
      return bySize != 0 ? bySize : a.key.compareTo(b.key);
    });
  final used = <String>{};
  final covers = <String, String?>{};
  for (final category in categories) {
    final posters = category.value
        .map((item) => item.poster)
        .where((p) => p.isNotEmpty);
    covers[category.key] =
        posters.where(used.add).firstOrNull ?? posters.firstOrNull;
  }
  return covers;
}

/// Alternate catalog types so a long movie catalog cannot bury TV shows.
List<CatalogItem> discoveryPreview(Map<String, List<CatalogItem>> groups) {
  final movies = groups['Movies'] ?? const <CatalogItem>[];
  final shows = groups['TV Shows'] ?? const <CatalogItem>[];
  return [
    for (var i = 0; i < 12; i++) ...[
      if (i < movies.length) movies[i],
      if (i < shows.length) shows[i],
    ],
  ].take(12).toList();
}

/// Browse the titles available from the user's addons before entering a query.
class SearchDiscovery extends StatefulWidget {
  const SearchDiscovery({super.key});

  @override
  State<SearchDiscovery> createState() => _SearchDiscoveryState();
}

class _SearchDiscoveryState extends State<SearchDiscovery> {
  Future<Map<String, List<CatalogItem>>>? _groups;
  static const _browseDelay = Duration(milliseconds: 300);
  final _scroll = ScrollController();
  String? get _selected =>
      GoRouterState.of(context).uri.queryParameters['category'];

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _select(String? name) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    context.go(
      Uri(
        path: '/search',
        queryParameters: name == null ? null : {'category': name},
      ).toString(),
    );
  }

  Future<Map<String, List<CatalogItem>>> _loadGroups(GoRouter router) async {
    bool active() => mounted && router.state.uri.path == '/search';
    // Open the search field immediately, but wait out the tab slide before
    // starting background catalog requests for a brief visit to Search.
    await Future<void>.delayed(_browseDelay);
    if (!active()) return const {};
    final items = <String, CatalogItem>{};
    try {
      final addons = await ApiCache.getCatalogAddons();
      if (!active()) return const {};
      final catalogs = addons
          .where(
            (addon) =>
                addon.enabledResources.contains('catalog') &&
                addon.manifest != null,
          )
          .expand(ApiCache.getCatalogs)
          .take(10);
      final results = await Future.wait(
        catalogs.map((catalog) async {
          try {
            return await ApiCache.getCatalogItems(catalog)
                .timeout(const Duration(seconds: 8));
          } catch (_) {
            return const <CatalogItem>[];
          }
        }),
      );
      if (!active()) return const {};
      for (final item in results.expand((items) => items)) {
        if (item.type == 'movie' || item.type == 'series') {
          items.putIfAbsent('${item.type}:${item.id}', () => item);
        }
      }
    } catch (_) {
      // The regular search field still works without catalog browse data.
    }
    final media = <String, List<CatalogItem>>{'Movies': [], 'TV Shows': []};
    final genres = <String, List<CatalogItem>>{};
    for (final item in items.values) {
      media[item.type == 'movie' ? 'Movies' : 'TV Shows']!.add(item);
      for (final genre in item.genres.map((g) => g.trim()).toSet()) {
        if (genre.isEmpty || media.containsKey(genre)) continue;
        (genres[genre] ??= []).add(item);
      }
    }
    final popular = genres.entries.toList()
      ..sort((a, b) {
        final count = b.value.length.compareTo(a.value.length);
        return count == 0 ? a.key.compareTo(b.key) : count;
      });
    return {
      for (final entry in media.entries)
        if (entry.value.isNotEmpty) entry.key: entry.value,
      for (final entry in popular.take(13)) entry.key: entry.value,
    };
  }

  @override
  Widget build(BuildContext context) {
    final screen = TvLayout.of(context);
    final compact = screen != ScreenType.desktop;
    final bottom = compact ? DockClearance.of(context) : 24.0;
    final width = MediaQuery.sizeOf(context).width;
    final columns = (width / MediaQuery.textScalerOf(context).scale(190))
        .floor()
        .clamp(MediaQuery.textScalerOf(context).scale(1) > 1.6 ? 1 : 2, 4);
    return FutureBuilder<Map<String, List<CatalogItem>>>(
      future: _groups ??= _loadGroups(GoRouter.of(context)),
      builder: (context, snapshot) {
        final groups = snapshot.data ?? const {};
        final names = groups.keys.toList();
        final selected = groups[_selected];
        final posters = categoryPosters(groups);
        final sparse = names.isNotEmpty && names.length <= 2;
        final preview = sparse && selected == null
            ? discoveryPreview(groups)
            : const <CatalogItem>[];
        return CustomScrollView(
          scrollCacheExtent: PosterCardShelf.prefetch,
          primary: false,
          controller: _scroll,
          slivers: [
            if (selected != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _selected!,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      PetalButton.ghost(
                        onPressed: () => _select(null),
                        child: const Text('All categories'),
                      ),
                    ],
                  ),
                ),
              ),
            if (snapshot.connectionState != ConnectionState.done)
              const SliverToBoxAdapter(
                child: Center(child: PetalActivityIndicator()),
              )
            else if (names.isEmpty)
              SliverToBoxAdapter(
                child: PetalStatus(
                  icon: LucideIcons.layoutGrid,
                  title: 'Categories are unavailable',
                  message: 'You can still search by name.',
                  action: PetalButton.secondary(
                    onPressed: () => setState(() => _groups = null),
                    child: const Text('Try again'),
                  ),
                ),
              )
            else if (selected == null) ...[
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: Text(
                    'Browse',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverGrid.builder(
                  gridDelegate: compact
                      ? SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: sparse ? names.length : columns,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: sparse
                              ? (names.length == 1 ? 3 : 16 / 9)
                              : 16 / 9,
                        )
                      : const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 280,
                          mainAxisSpacing: 16,
                          crossAxisSpacing: 16,
                          childAspectRatio: 16 / 9,
                        ),
                  itemCount: names.length,
                  itemBuilder: (context, index) {
                    final name = names[index];
                    return _tile(name, posters[name], index);
                  },
                ),
              ),
            ],
            if (preview.isNotEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 24, 20, 12),
                  child: Text(
                    'Explore titles',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            if (preview.isNotEmpty || selected != null)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverGrid.builder(
                  gridDelegate: PosterGridDelegate(
                    context,
                    captions: true,
                    fillWidth: compact,
                  ),
                  itemCount: (selected ?? preview).length,
                  itemBuilder: (_, index) =>
                      SearchTitleCard(item: (selected ?? preview)[index]),
                ),
              ),
            SliverToBoxAdapter(child: SizedBox(height: bottom)),
          ],
        );
      },
    );
  }

  Widget _tile(String name, String? poster, int index) {
    const colors = [
      Color(0xFF1E536B),
      Color(0xFF73402D),
      Color(0xFF453077),
      Color(0xFF285C52),
      Color(0xFF7E3256),
      Color(0xFF254677),
    ];
    final tint = colors[index % colors.length];
    return Semantics(
      button: true,
      child: HoverableItem(
        orientation: Orientation.landscape,
        onTap: () => _select(name),
        image: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: tint),
            MediaArtwork(
              imageUrl: poster == null ? null : Api.proxyImage(poster),
              cacheWidth: 384,
              fallback: Align(
                alignment: const Alignment(.75, -.5),
                child: Icon(
                  name == 'Movies'
                      ? LucideIcons.film
                      : name == 'TV Shows'
                      ? LucideIcons.tv
                      : LucideIcons.clapperboard,
                  color: const Color(0x99FFFFFF),
                  size: 36,
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    tint.withValues(alpha: .24),
                    tint.withValues(alpha: .5),
                    const Color(0xED0C0C11),
                  ],
                  stops: const [0, .62, 1],
                ),
              ),
            ),
          ],
        ),
        extraWidget: Positioned(
          left: 12,
          bottom: 10,
          right: 12,
          child: LayoutBuilder(
            builder: (_, constraints) => FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth.clamp(114.0, double.infinity),
                ),
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
