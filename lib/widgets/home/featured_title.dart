import 'dart:typed_data';

import 'package:petal/api/cache/artwork_cache.dart';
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
  late Future<({Uint8List bytes, bool svg})?> _lookup = _resolve();

  Future<({Uint8List bytes, bool svg})?> _resolve() {
    final logo = widget.logo, id = widget.tmdbId, type = widget.type;
    return (() async {
      final path = logo.isNotEmpty
          ? logo
          : id != null && type != null
          ? await TMDB.titleLogo(id, type)
          : null;
      if (path == null || path.isEmpty) return null;
      final file = await ArtworkCache.logoFile(Api.proxyImage(path));
      return (
        bytes: await file.readAsBytes(),
        svg: Uri.parse(path).path.toLowerCase().endsWith('.svg'),
      );
    })().timeout(const Duration(seconds: 2), onTimeout: () => null);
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
    // Rest wide logos on the line below instead of floating in the slot.
    final alignment = widget.centered ? Alignment.bottomCenter : Alignment.bottomLeft;
    // Wrap at the available width, then scale down only if the wrapped title
    // is taller than the artwork slot. Don't clip the last line or ellipsize it.
    final fallback = LayoutBuilder(
      builder: (context, constraints) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth),
          child: Text(
            widget.title,
            style: widget.style,
            softWrap: true,
            textAlign: widget.centered ? TextAlign.center : TextAlign.start,
          ),
        ),
      ),
    );
    return Semantics(
      label: widget.title,
      excludeSemantics: true,
      child: SizedBox(
        width: widget.centered ? 320 : 480,
        height: widget.centered ? 92 : 108,
        child: FutureBuilder<({Uint8List bytes, bool svg})?>(
          future: _lookup,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done)
              return fallback;
            final art = snapshot.data;
            if (art == null) return fallback;
            Widget error(
              BuildContext context,
              Object error,
              StackTrace? trace,
            ) => fallback;
            return art.svg
                ? SvgPicture.memory(
                    art.bytes,
                    placeholderBuilder: (_) => fallback,
                    fit: BoxFit.contain,
                    alignment: alignment,
                    errorBuilder: error,
                  )
                : Image.memory(
                    art.bytes,
                    frameBuilder: (_, child, frame, _) => frame == null ? fallback : child,
                    fit: BoxFit.contain,
                    alignment: alignment,
                    errorBuilder: error,
                  );
          },
        ),
      ),
    );
  }
}
