import 'package:petal/widgets/media/poster_card_shelf.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/api_cache.dart';
import 'package:petal/models/catalog_item.dart';
import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/widgets/catalog/catalog_item_widget.dart';
import 'package:petal/widgets/catalog/hoverable_item.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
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
    final bottom = compact
        ? IosNavigationDock.clearance + MediaQuery.viewPaddingOf(context).bottom
        : 24.0;
    final width = MediaQuery.sizeOf(context).width;
    final columns = (width / MediaQuery.textScalerOf(context).scale(120))
        .floor()
        .clamp(2, screen == ScreenType.tablet ? 5 : 3);
    return FutureBuilder<Map<String, List<CatalogItem>>>(
      future: _groups ??= _loadGroups(GoRouter.of(context)),
      builder: (context, snapshot) {
        final groups = snapshot.data ?? const {};
        final names = groups.keys.toList();
        final selected = groups[_selected];
        final posters = categoryPosters(groups);
        return CustomScrollView(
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
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    spacing: 12,
                    children: [
                      const Text(
                        'Categories are unavailable. You can still search above.',
                        textAlign: TextAlign.center,
                      ),
                      PetalButton.secondary(
                        onPressed: () => setState(() => _groups = null),
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverGrid.builder(
                  gridDelegate: selected != null
                      ? PosterGridDelegate(context)
                      : compact
                      ? SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 2 / 3,
                        )
                      : const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 184,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 14,
                          childAspectRatio: 2 / 3,
                        ),
                  itemCount: selected?.length ?? names.length,
                  itemBuilder: (context, index) {
                    if (selected != null)
                      return CatalogItemWidget(catalogItem: selected[index]);
                    final name = names[index];
                    return _tile(name, posters[name], index);
                  },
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
        onTap: () => _select(name),
        image: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: tint),
            if (poster != null)
              MediaArtwork(imageUrl: Api.proxyImage(poster), cacheWidth: 384),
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
          left: 9,
          bottom: 10,
          right: 8,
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
