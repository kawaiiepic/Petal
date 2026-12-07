import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/models/media_type.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class FeaturedTitle extends StatefulWidget {
  const FeaturedTitle({
    super.key,
    required this.logo,
    required this.title,
    required this.style,
    this.tmdbId,
    this.type,
    this.centered = false,
  });

  final String logo;
  final String title;
  final TextStyle style;
  final bool centered;

  final int? tmdbId;
  final MediaType? type;

  @override
  State<FeaturedTitle> createState() => _FeaturedTitleState();
}

class _FeaturedTitleState extends State<FeaturedTitle> {
  late Future<String?>? _lookup = _resolve();
  Future<String?>? _resolve() {
    if (widget.logo.isNotEmpty || widget.tmdbId == null || widget.type == null)
      return null;
    return TMDB.titleLogo(widget.tmdbId!, widget.type!);
  }

  @override
  void didUpdateWidget(FeaturedTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.logo != widget.logo ||
        oldWidget.tmdbId != widget.tmdbId ||
        oldWidget.type != widget.type) {
      _lookup = _resolve();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_lookup == null) return _title(widget.logo);
    return FutureBuilder<String?>(
      future: _lookup,
      builder: (context, snapshot) =>
          snapshot.connectionState == ConnectionState.done
          ? _title(snapshot.data ?? '')
          : const SizedBox.shrink(),
    );
  }

  Widget _title(String logo) {
    final title = widget.title,
        centered = widget.centered,
        style = widget.style;
    final fallback = Text(
      title,
      style: style,
      maxLines: 2,
      textAlign: centered ? TextAlign.center : TextAlign.start,
      overflow: TextOverflow.ellipsis,
    );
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
            ? SvgPicture.network(
                url,
                fit: BoxFit.contain,
                alignment: alignment,
                placeholderBuilder: (_) => const SizedBox.shrink(),
                errorBuilder: (_, _, _) =>
                    Align(alignment: alignment, child: fallback),
              )
            : CachedNetworkImage(
                key: ValueKey(url),
                imageUrl: url,
                fit: BoxFit.contain,
                alignment: alignment,
                placeholder: (_, _) => const SizedBox.shrink(),
                errorWidget: (_, _, _) =>
                    Align(alignment: alignment, child: fallback),
              ),
      ),
    );
  }
}
