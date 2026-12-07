import 'package:go_router/go_router.dart';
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
          final name =
              (provider ? row['provider_name'] : row['title'] ?? row['name'])
                  as String?;
          final path = row['poster_path'];
          return MediaCard(
            label: name,
            imageUrl: path == null
                ? null
                : 'https://image.tmdb.org/t/p/w342$path',
            target: provider
                ? null
                : MediaCardTarget(
                    tmdbId: row['id'] as int,
                    type: widget.feed.type == 'tv'
                        ? MediaType.show
                        : MediaType.movie,
                  ),
            showDefaultContextMenu: !provider,
            overlay: !provider
                ? null
                : Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: ColoredBox(
                      color: const Color(0xC0000000),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          name ?? '',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
            onTap: () => context.push(
              provider
                  ? Uri(
                      path: '/petal-catalog',
                      queryParameters: {
                        'provider': '${row['provider_id']}',
                        'name': name,
                        'type': row['type'],
                      },
                    ).toString()
                  : '/${widget.feed.type == 'tv' ? 'series' : 'movie'}?tmdb=${row['id']}',
            ),
          );
        },
      );
    },
  );
}
