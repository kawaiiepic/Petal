import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/theme/app_theme.dart';
import 'package:petal/widgets/overview/overview_inset.dart';
import 'package:petal/widgets/overview/overview_synopsis.dart';
import 'package:petal/theme/status_bar.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/widgets/home/featured_title.dart';
import 'package:petal/widgets/media/media_artwork.dart';
import 'package:petal/widgets/overview/overview_hero_shade.dart';
import 'package:petal/widgets/overview/overview_platform_badge.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Shared by title pages and episode sheets. Keep a quiet surface behind the
/// text while artwork loads, including when no backdrop is available.
class OverviewBackdrop extends StatelessWidget {
  const OverviewBackdrop({
    super.key,
    this.url,
    this.alignment = Alignment.center,
    this.sideShade = false,
  });
  final String? url;
  final Alignment alignment;

  /// Also darken the left edge, behind text that sits there.
  final bool sideShade;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF3D4149), Color(0xFF25282E), Color(0xFF131417)],
          ),
        ),
      ),
      if (url?.isNotEmpty == true)
        MediaArtwork(
          imageUrl: url,
          alignment: alignment,
          fallback: const SizedBox.expand(),
        ),
      const OverviewHeroShade(),
      if (sideShade)
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xB308090C), Color(0x0008090C)],
              stops: [0, .62],
            ),
          ),
        ),
    ],
  );
}

/// Full-bleed artwork with the title, its category, playback, a short synopsis
/// and the key facts over the lower part. Phones center the title and actions.
class OverviewHero extends StatelessWidget {
  const OverviewHero({
    super.key,
    required this.type,
    required this.id,
    required this.title,
    required this.actions,
    this.logo,
    this.backdrop,
    this.progress,
    this.genres = const [],
    this.synopsis,
    this.facts = const [],
  });
  final MediaType type;
  final int? id;
  final String? title, logo, backdrop, synopsis;
  final List<String> genres, facts;
  final Widget actions;
  final Widget? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final size = MediaQuery.sizeOf(context);
    final compact = TvLayout.isCompact(context);
    final leading = OverviewInset.of(context);
    final name = title?.trim() ?? '';
    final displayTitle = name.isEmpty ? 'Untitled' : name;
    final align = compact ? TextAlign.center : TextAlign.start;
    final style = TextStyle(
      color: Colors.white,
      fontSize: size.width < 600 ? 32 : 46,
      height: 1.08,
      letterSpacing: -.8,
      fontWeight: FontWeight.w700,
    );
    final hasImage = backdrop?.isNotEmpty == true;
    // Hold the full height while the title loads.
    final minHeight = !hasImage && title != null
        ? 238.0
        : compact
        ? (size.height * .68).clamp(380.0, 620.0)
        : (size.height * .78).clamp(420.0, 820.0);
    final background = OverviewBackdrop(
      url: backdrop,
      alignment: compact ? Alignment.topCenter : Alignment.center,
      sideShade: !compact,
    );
    return Stack(
      children: [
        Positioned.fill(
          child: PetalStatusBar(
            brightness: Brightness.dark,
            // Dissolve into a dark page. A light page keeps a clean edge.
            child: theme.brightness == Brightness.light
                ? background
                : ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (bounds) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black, Colors.black, Colors.transparent],
                      stops: [0, .72, 1],
                    ).createShader(bounds),
                    child: background,
                  ),
          ),
        ),
        if (top > 0)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: top + 30,
            child: const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x99000000),
                      Color(0x88000000),
                      Color(0x00000000),
                    ],
                    stops: [0, .6, 1],
                  ),
                ),
              ),
            ),
          ),
        if (id != null) OverviewPlatformBadge(tmdbId: id!, type: type),
        Container(
          width: double.infinity,
          constraints: BoxConstraints(minHeight: minHeight),
          alignment: compact ? Alignment.bottomCenter : Alignment.bottomLeft,
          padding: EdgeInsets.fromLTRB(
            leading + (compact ? 16 : 32),
            top + 68,
            compact ? 16 : 32,
            20,
          ),
          // The artwork is always dark, so its controls are too.
          child: Theme(
            data: theme.copyWith(colorScheme: () => AppTheme.darkScheme),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: compact
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              spacing: 14,
              children: [
                if (title != null)
                  Semantics(
                    header: true,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: logo?.isNotEmpty == true
                          ? FeaturedTitle(
                              title: displayTitle,
                              logo: logo!,
                              style: style,
                              centered: compact,
                            )
                          : Text(displayTitle, style: style, textAlign: align),
                    ),
                  ),
                if (title != null)
                  Text(
                    [
                      type == MediaType.movie ? 'Movie' : 'TV Show',
                      ...genres.take(2),
                    ].join(' · '),
                    textAlign: align,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                actions,
                if (synopsis?.trim().isNotEmpty == true)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: OverviewSynopsis(
                      title: displayTitle,
                      text: synopsis!.trim(),
                    ),
                  ),
                if (facts.isNotEmpty)
                  SizedBox(
                    width: compact ? double.infinity : null,
                    child: Text(
                      facts.join(' · '),
                      style: const TextStyle(
                        color: Color(0xFFC4C6CB),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                if (progress != null)
                  SizedBox(
                    width: compact ? double.infinity : 260,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: progress,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
