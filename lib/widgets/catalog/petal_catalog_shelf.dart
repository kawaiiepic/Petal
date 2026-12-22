import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' show InkWell, Material;
import 'package:go_router/go_router.dart';
import 'package:petal/api/petal_catalog.dart';
import 'package:petal/widgets/home_section.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/media/media_shelf.dart';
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
      final compact = MediaQuery.sizeOf(context).width < 600;
      return HomeSection(
        title: CatalogFeed.providers.label,
        child: MediaShelf(
          cardWidth: compact ? 152 : 188,
          cardHeight: compact ? 66 : 76,
          spacing: compact ? 8 : 12,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          itemCount: rows?.length ?? 6,
          itemBuilder: (context, index) {
            if (rows == null) return const _ProviderTile();
            final row = rows[index];
            final path = row['logo_path'];
            return _ProviderTile(
              name: row['provider_name'] as String,
              logoPath: path is String && path.isNotEmpty ? path : null,
              onTap: () => context.push(
                Uri(
                  path: '/petal-catalog',
                  queryParameters: {'provider': '${row['provider_id']}'},
                ).toString(),
                extra: row['provider_name'],
              ),
            );
          },
        ),
      );
    },
  );
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({this.name, this.logoPath, this.onTap});

  final String? name, logoPath;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = name;
    final path = logoPath;
    final initial = label?.trim() ?? '';
    final fallback = Center(
      child: ExcludeSemantics(
        child: Text(
          initial.isEmpty ? '•' : initial.characters.first.toUpperCase(),
          style: TextStyle(
            color: colors.mutedForeground,
            fontSize: 19,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
    return Material(
      color: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: colors.primary.withValues(alpha: .08),
        focusColor: colors.primary.withValues(alpha: .16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            spacing: 8,
            children: [
              SizedBox.square(
                dimension: 40,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: ColoredBox(
                    color: colors.muted,
                    child: label == null
                        ? null
                        : path == null
                        ? fallback
                        : CachedNetworkImage(
                            imageUrl: 'https://image.tmdb.org/t/p/w92$path',
                            fit: BoxFit.contain,
                            memCacheWidth: 92,
                            errorWidget: (_, _, _) => fallback,
                          ),
                  ),
                ),
              ),
              Expanded(
                child: label == null
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: .75,
                          child: Container(
                            height: 10,
                            decoration: BoxDecoration(
                              color: colors.muted,
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                        ),
                      )
                    : Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.cardForeground,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
              if (label != null)
                Icon(
                  LucideIcons.chevronRight,
                  size: 13,
                  color: colors.mutedForeground,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
