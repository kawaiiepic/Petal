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
    final colors = Theme.of(context).colorScheme;
    final hasTitle = !loading && name.isNotEmpty;
    final surface = Container(
      decoration: BoxDecoration(
        color: colors.muted,
        gradient: hasTitle
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(
                    colors.primary.withValues(
                      alpha: .10 + (name.hashCode % 5) * .04,
                    ),
                    colors.muted,
                  ),
                  colors.card,
                ],
              )
            : null,
      ),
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
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.15,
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
