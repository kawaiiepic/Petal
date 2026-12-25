import 'package:petal/widgets/media/poster_monogram.dart';
import 'package:petal/utils/thumbnail_url.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:petal/widgets/media/media_artwork_placeholder.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class MediaArtwork extends StatelessWidget {
  final String? imageUrl;
  final String? fallbackTitle;
  final String? monogramTitle;
  final Widget? fallback;
  final bool isLoading;
  final BoxFit fit;
  final Alignment alignment;
  final int? cacheWidth;
  const MediaArtwork({
    super.key,
    this.imageUrl,
    this.fallbackTitle,
    this.monogramTitle,
    this.fallback,
    this.isLoading = false,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.cacheWidth,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const MediaArtworkPlaceholder(loading: true);
    final url = imageUrl?.trim();
    final unavailable =
        fallback ??
        (monogramTitle?.trim().isNotEmpty == true
            ? PosterMonogram(title: monogramTitle!)
            : MediaArtworkPlaceholder(title: fallbackTitle));
    if (url == null || url.isEmpty) return unavailable;
    return CachedNetworkImage(
      imageUrl: cacheWidth == null ? url : thumbnailUrl(url, cacheWidth!),
      fit: fit,
      alignment: alignment,
      memCacheWidth: cacheWidth,
      fadeInDuration: Duration.zero,
      placeholder: (_, _) =>
          fallback ?? const MediaArtworkPlaceholder(loading: true),
      errorWidget: (_, _, _) => unavailable,
    );
  }
}
