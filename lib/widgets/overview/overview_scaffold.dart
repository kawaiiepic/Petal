import 'package:petal/models/tmdb/cast_member.dart';
import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/widgets/overview/overview_inset.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/widgets/overview/cast_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shadcn_flutter_skeletonizer/shadcn_flutter_skeletonizer.dart';

/// Scrolling layout shared by the movie and show overviews.
class OverviewScaffold extends StatelessWidget {
  const OverviewScaffold({
    super.key,
    required this.controller,
    required this.loading,
    required this.hero,
    required this.children,
  });
  final ScrollController controller;
  final bool loading;
  final Widget hero;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final compact = TvLayout.isCompact(context);
    // Title artwork runs behind the desktop sidebar; text starts beside it.
    final leading = compact ? 0.0 : OverviewInset.of(context);
    return Container(
      color: compact ? Theme.of(context).colorScheme.background : null,
      child: CustomScrollView(
        controller: controller,
        slivers: [
          SliverToBoxAdapter(child: hero),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                leading + (compact ? 16 : 32),
                16,
                compact ? 16 : 32,
                16 + (compact ? DockClearance.of(context) : 16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children,
              ),
            ),
          ),
        ],
      ),
    ).asSkeleton(enabled: loading);
  }
}

/// A titled overview row, such as recommendations or cast.
class OverviewSection extends StatelessWidget {
  const OverviewSection({
    super.key,
    required this.title,
    required this.child,
    this.spacing = 20,
  });
  final String title;
  final Widget child;
  final double spacing;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(height: spacing),
      Skeleton.keep(
        child: Text(
          title,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ).h4,
      ),
      const SizedBox(height: 12),
      child,
    ],
  );
}

/// Cast row, with placeholders while [cast] is unavailable.
class CastShelf extends StatelessWidget {
  const CastShelf({
    super.key,
    required this.cast,
    this.fallbackIcon = BootstrapIcons.personFill,
  });
  final List<CastMember>? cast;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) => SizedBox(
    // Portrait, gap, two caption lines, and room for a lifted card.
    height: CastCard.portrait + 20 + MediaQuery.textScalerOf(context).scale(38),
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(vertical: 6),
      itemCount: cast?.length ?? 3,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (_, i) =>
          CastCard(fallbackIcon: fallbackIcon, member: cast?[i]),
    ),
  );
}
