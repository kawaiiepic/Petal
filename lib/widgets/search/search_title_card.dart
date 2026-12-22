import 'package:go_router/go_router.dart';
import 'package:petal/models/catalog_item.dart';
import 'package:petal/widgets/catalog/catalog_item_widget.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class SearchTitleCard extends StatelessWidget {
  const SearchTitleCard({super.key, required this.item});
  final CatalogItem? item;

  @override
  Widget build(BuildContext context) {
    final item = this.item;
    final colors = Theme.of(context).colorScheme;
    final meta = item == null
        ? ''
        : [
            if (item.year > 0) '${item.year}',
            item.type == 'movie' ? 'Movie' : 'TV Show',
          ].join(' · ');
    void open() {
      if (item == null) return;
      final type = item.type == 'movie' ? 'movie' : 'series';
      final key = int.tryParse(item.id) == null ? 'imdb' : 'tmdb';
      context.push('/$type?$key=${Uri.encodeQueryComponent(item.id)}');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 2 / 3,
          child: CatalogItemWidget(catalogItem: item, showCaption: false),
        ),
        const SizedBox(height: 6),
        if (item == null) ...[
          Container(
            height: 12,
            width: 74,
            decoration: BoxDecoration(
              color: colors.muted,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 5),
          Container(
            height: 10,
            width: 46,
            decoration: BoxDecoration(
              color: colors.muted,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ] else
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: open,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.15,
                    color: colors.mutedForeground,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
