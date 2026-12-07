import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:petal/api/petal_catalog.dart';
import 'package:petal/models/media_card_target.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/widgets/home_section.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class PetalCatalogShelf extends StatefulWidget {
  const PetalCatalogShelf({super.key, required this.feed});
  final CatalogFeed feed;

  @override
  State<PetalCatalogShelf> createState() => _PetalCatalogShelfState();
}

class _PetalCatalogShelfState extends State<PetalCatalogShelf> {
  late Future<List<Map>> _items;
  String? _region;
  Future<List<Map>> _load() => widget.feed == CatalogFeed.providers
      ? PetalCatalog.providers(_region!)
      : PetalCatalog.titles(widget.feed);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final region =
        Localizations.maybeLocaleOf(context)?.countryCode ??
        View.of(context).platformDispatcher.locale.countryCode ??
        'US';
    if (region != _region) {
      _region = region;
      _items = _load();
    }
  }

  @override
  void didUpdateWidget(PetalCatalogShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.feed != widget.feed) _items = _load();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map>>(
    future: _items,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return HomeSection(
          title: widget.feed.label,
          child: PetalButton.outline(
            onPressed: () => setState(() => _items = _load()),
            child: const Text('Retry'),
          ),
        );
      }
      final rows = snapshot.data;
      if (rows != null && rows.isEmpty) return const SizedBox.shrink();
      return HomeSection.posters(
        title: widget.feed.label,
        itemCount: rows?.length ?? 6,
        itemBuilder: (context, index) {
          if (rows == null) return const MediaCard(isLoading: true);
          final row = rows[index];
          final provider = widget.feed == CatalogFeed.providers;
          if (provider) {
            final name = row['provider_name'] as String;
            final path = row['logo_path'];
            final fallback = Center(
              child: Text(name, textAlign: TextAlign.center),
            );
            return MediaCard(
              label: name,
              showDefaultContextMenu: false,
              image: ColoredBox(
                color: Theme.of(context).colorScheme.muted,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: path is! String || path.isEmpty
                      ? fallback
                      : CachedNetworkImage(
                          imageUrl: 'https://image.tmdb.org/t/p/w185$path',
                          fit: BoxFit.contain,
                          memCacheWidth: 185,
                          errorWidget: (_, _, _) => fallback,
                        ),
                ),
              ),
              onTap: () => context.push(
                Uri(
                  path: '/petal-catalog',
                  queryParameters: {
                    'provider': '${row['provider_id']}',
                  },
                ).toString(),
              ),
            );
          }
          final path = row['poster_path'];
          return MediaCard(
            showTitleOnArtworkError: true,
            label: (row['title'] ?? row['name']) as String?,
            imageUrl: path == null
                ? null
                : 'https://image.tmdb.org/t/p/w342$path',
            target: MediaCardTarget(
              tmdbId: row['id'] as int,
              type: widget.feed.type == 'tv' ? MediaType.show : MediaType.movie,
            ),
            onTap: () => context.push(
              '/${widget.feed.type == 'tv' ? 'series' : 'movie'}?tmdb=${row['id']}',
            ),
          );
        },
      );
    },
  );
}
