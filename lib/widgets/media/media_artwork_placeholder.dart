import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shadcn_flutter_skeletonizer/shadcn_flutter_skeletonizer.dart';

/// Artwork keeps the card's dimensions while loading, missing, or unavailable.
class MediaArtworkPlaceholder extends StatelessWidget {
  final bool loading;
  final String? title;
  const MediaArtworkPlaceholder({super.key, this.loading = false, this.title});

  @override
  Widget build(BuildContext context) {
    final name = title?.trim() ?? '';
    final surface = Container(
      color: Theme.of(context).colorScheme.muted,
      child: loading
          ? null
          : Center(
              child: name.isEmpty
                  ? const Icon(LucideIcons.imageOff, size: 24)
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: ExcludeSemantics(
                        child: Text(
                          name,
                          textAlign: TextAlign.center,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.foreground,
                          ),
                        ),
                      ),
                    ),
            ),
    );
    return loading
        ? ExcludeSemantics(child: surface.asSkeleton(leaf: true).asSkeleton())
        : Semantics(label: 'Artwork unavailable', child: surface);
  }
}
