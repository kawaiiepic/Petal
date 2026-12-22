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
  const OverviewBackdrop({super.key, this.url});
  final String? url;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF733554), Color(0xFF382336), Color(0xFF191420)],
          ),
        ),
      ),
      if (url?.isNotEmpty == true)
        MediaArtwork(imageUrl: url, fallback: const SizedBox.expand()),
      const OverviewHeroShade(),
    ],
  );
}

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
  });
  final MediaType type;
  final int? id;
  final String? title, logo, backdrop;
  final Widget actions;
  final Widget? progress;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final width = MediaQuery.sizeOf(context).width;
    final name = title?.trim() ?? '';
    final displayTitle = name.isEmpty ? 'Untitled' : name;
    final style = TextStyle(
      color: Colors.white,
      fontSize: width < 600 ? 32 : 42,
      height: 1.08,
      letterSpacing: -.8,
      fontWeight: FontWeight.w700,
    );
    final hasImage = backdrop?.isNotEmpty == true;
    return Stack(
      children: [
        Positioned.fill(
          child: PetalStatusBar(
            brightness: Brightness.dark,
            child: OverviewBackdrop(url: backdrop),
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
          constraints: BoxConstraints(
            minHeight: hasImage ? (width * .58).clamp(320.0, 420.0) : 238,
          ),
          alignment: Alignment.bottomLeft,
          padding: EdgeInsets.fromLTRB(16, top + 68, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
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
                          )
                        : Text(displayTitle, style: style),
                  ),
                ),
              actions,
            ],
          ),
        ),
        if (progress != null)
          Positioned(left: 0, right: 0, bottom: 0, child: progress!),
      ],
    );
  }
}
