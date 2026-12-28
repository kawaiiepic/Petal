import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:petal/api/cache/artwork_cache.dart';
import 'package:petal/utils/thumbnail_url.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:petal/api/api.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// TMDB's transparent title artwork. Missing artwork leaves the image untouched.
class MediaTitleLogo extends StatefulWidget {
  final String url;
  final Alignment alignment;
  const MediaTitleLogo({super.key, required this.url, this.alignment = Alignment.topLeft});

  @override
  State<MediaTitleLogo> createState() => _MediaTitleLogoState();
}

class _MediaTitleLogoState extends State<MediaTitleLogo> {
  late Future<Uint8List>? _svg;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MediaTitleLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _load();
  }

  void _load() {
    _svg = Uri.parse(widget.url).path.toLowerCase().endsWith('.svg')
        ? ArtworkCache.logoFile(Api.proxyImage(widget.url))
              .then((file) => file.readAsBytes())
        : null;
  }

  @override
  Widget build(BuildContext context) {
    if (_svg != null) {
      return FutureBuilder<Uint8List>(
        future: _svg,
        builder: (context, snapshot) => snapshot.hasData
            ? SvgPicture.memory(
                snapshot.data!,
                fit: BoxFit.contain,
                alignment: widget.alignment,
              )
            : const SizedBox.shrink(),
      );
    }
    final pixels = (140 * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(1, 660);
    final url = Api.proxyImage(thumbnailUrl(widget.url, pixels));
    return CachedNetworkImage(
      imageUrl: url,
      cacheKey: ArtworkCache.decorationKey(url),
      memCacheWidth: pixels,
      fit: BoxFit.contain,
      alignment: widget.alignment,
      fadeInDuration: Duration.zero,
      placeholder: (_, _) => const SizedBox.shrink(),
      errorWidget: (_, _, _) => const SizedBox.shrink(),
    );
  }
}
