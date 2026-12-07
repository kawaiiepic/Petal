import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:petal/api/petal_catalog.dart';
import 'package:petal/widgets/home_section.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class ProviderShelf extends StatefulWidget {
  const ProviderShelf({super.key});

  @override
  State<ProviderShelf> createState() => _ProviderShelfState();
}

class _ProviderShelfState extends State<ProviderShelf> {
  late Future<List<Map>> _items;
  String? _region;
  Future<List<Map>> _load() => PetalCatalog.providers(_region!);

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
  Widget build(BuildContext context) => FutureBuilder<List<Map>>(
    future: _items,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return HomeSection(
          title: CatalogFeed.providers.label,
          child: PetalButton.outline(
            onPressed: () => setState(() => _items = _load()),
            child: const Text('Retry'),
          ),
        );
      }
      final rows = snapshot.data;
      if (rows != null && rows.isEmpty) return const SizedBox.shrink();
      return HomeSection.posters(
        title: CatalogFeed.providers.label,
        itemCount: rows?.length ?? 6,
        itemBuilder: (context, index) {
          if (rows == null) return const MediaCard(isLoading: true);
          final row = rows[index];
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
                queryParameters: {'provider': '${row['provider_id']}'},
              ).toString(),
            ),
          );
        },
      );
    },
  );
}
