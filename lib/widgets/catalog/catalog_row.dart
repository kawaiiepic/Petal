import 'package:go_router/go_router.dart';
import 'package:petal/models/catalog.dart';
import 'package:petal/models/catalog_item.dart';
import 'package:petal/widgets/catalog/catalog_item_widget.dart';
import 'package:petal/widgets/home_section.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class CatalogRow extends StatelessWidget {
  final Catalog? catalog;
  final List<CatalogItem>? catalogItems;
  final String? title;
  const CatalogRow({
    super.key,
    this.title,
    required this.catalog,
    required this.catalogItems,
  });

  @override
  Widget build(BuildContext context) {
    final type = catalog?.type ?? 'movie';
    final label = type.isEmpty
        ? ''
        : '${type[0].toUpperCase()}${type.substring(1)}';
    final ranked = catalog?.id == 'top';
    final labelText = ranked
        ? 'Top 10 ${type == 'movie' ? 'Movies' : 'TV Shows'}'
        : catalog == null
        ? 'Popular ― Movie'
        : '${catalog!.name} ― $label';
    final count = catalogItems?.length ?? 10;
    return HomeSection.posters(
      title: title ?? labelText,
      // The chart stops at ten; its heading opens the rest.
      onOpen: ranked
          ? () => context.push('/petal-catalog?type=${type == 'movie' ? 'movie' : 'tv'}')
          : null,
      itemCount: ranked && count > 10 ? 10 : count,
      itemBuilder: (context, index) {
        final item = catalogItems?[index];
        return CatalogItemWidget(
          key: ValueKey(item?.id ?? 'skeleton-$index'),
          catalogItem: item,
          rank: ranked && item != null && index < 10 ? index + 1 : null,
        );
      },
    );
  }
}
