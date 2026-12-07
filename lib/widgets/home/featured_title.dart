import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:petal/api/api.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class FeaturedTitle extends StatelessWidget {
  const FeaturedTitle({super.key, required this.logo, required this.title,
    required this.style, this.centered = false});

  final String logo;
  final String title;
  final TextStyle style;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final fallback = Text(title, style: style, maxLines: 2,
        textAlign: centered ? TextAlign.center : TextAlign.start,
        overflow: TextOverflow.ellipsis);
    if (logo.trim().isEmpty) return fallback;
    final url = Api.proxyImage(logo);
    final alignment = centered ? Alignment.center : Alignment.centerLeft;
    return Semantics(
      label: title,
      excludeSemantics: true,
      child: SizedBox(
        width: centered ? 320 : 480,
        height: centered ? 92 : 108,
        child: Uri.tryParse(logo)?.path.toLowerCase().endsWith('.svg') == true
            ? SvgPicture.network(url, fit: BoxFit.contain, alignment: alignment,
                placeholderBuilder: (_) => const SizedBox.shrink(),
                errorBuilder: (_, _, _) => Align(alignment: alignment, child: fallback))
            : CachedNetworkImage(key: ValueKey(url), imageUrl: url, fit: BoxFit.contain,
                alignment: alignment, placeholder: (_, _) => const SizedBox.shrink(),
                errorWidget: (_, _, _) => Align(alignment: alignment, child: fallback)),
      ),
    );
  }
}
