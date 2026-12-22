import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart' as ios;
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

enum DockDestination {
  home('/', 'Home', ios.CupertinoIcons.house_fill),
  collection('/collection', 'Collection', ios.CupertinoIcons.square_stack),
  history('/history', 'History', ios.CupertinoIcons.clock),
  downloads('/downloads', 'Downloads', ios.CupertinoIcons.arrow_down_circle),
  search('/search', 'Search', ios.CupertinoIcons.search);

  const DockDestination(this.path, this.label, this.icon);

  final String path;
  final String label;
  final IconData icon;
}

class IosNavigationDock extends StatelessWidget {
  const IosNavigationDock({
    super.key,
    required this.selectedDestination,
    required this.onSelected,
  });

  // Leave enough space for content above the floating dock.
  static const clearance = 76.0;
  static const miniPlayerClearance = 60.0;

  final DockDestination selectedDestination;
  final ValueChanged<DockDestination> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = scheme.primary;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      // GlassTabBar fits each icon and caption as one unit. A shared limit
      // keeps longer captions from shrinking only their own icon.
      child: LayoutBuilder(
        builder: (context, constraints) {
          final large = MediaQuery.textScalerOf(context).scale(11) > 14;
          final maxScale = (constraints.maxWidth / 350).clamp(1.0, 1.25);
          return MediaQuery.withClampedTextScaling(
            maxScaleFactor: maxScale,
            child: glass.GlassTabBar.bottom(
              tabs: [
                for (final destination in DockDestination.values)
                  glass.GlassTab(
                    icon: Icon(destination.icon),
                    label: destination.label,
                  ),
              ],
              selectedIndex: selectedDestination.index,
              onTabSelected: (index) =>
                  onSelected(DockDestination.values[index]),
              barHeight: 60,
              iconSize: large ? 25 : 22,
              iconLabelSpacing: 2,
              labelFontSize: constraints.maxWidth < 330 ? 10 : 11,
              horizontalPadding: 0,
              verticalPadding: 0,
              selectedIconColor: selected,
              selectedLabelColor: selected,
              unselectedIconColor: scheme.foreground,
              unselectedLabelColor: scheme.foreground,
              indicatorColor: selected.withValues(alpha: .15),
            ),
          );
        },
      ),
    );
  }
}

/// A single source of truth for the floating dock's scroll clearance.
class DockClearance extends InheritedWidget {
  const DockClearance({super.key, required this.bottom, required super.child});
  final double bottom;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DockClearance>()?.bottom ?? 0;

  static double calculate({
    required bool visible,
    required double safeBottom,
    required bool miniExpanded,
  }) => visible
      ? safeBottom +
            IosNavigationDock.clearance +
            (miniExpanded ? IosNavigationDock.miniPlayerClearance : 0)
      : 0;

  @override
  bool updateShouldNotify(DockClearance oldWidget) =>
      bottom != oldWidget.bottom;
}
