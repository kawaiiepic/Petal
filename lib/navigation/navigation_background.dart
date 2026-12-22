import 'package:flutter/cupertino.dart' show CupertinoTheme;
import 'package:petal/navigation/tv_layout.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class NavigationBackground extends StatelessWidget {
  const NavigationBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    if (TvLayout.isCompact(context)) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: colors.background,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              dark ? const Color(0xFF32212D) : const Color(0xFFFFE9F0),
              Color.alphaBlend(colors.primary.withValues(alpha: .035), colors.background),
              colors.background,
            ],
          ),
        ),
        child: child,
      );
    }

    final decoration = BoxDecoration(
      color: colors.background,
      gradient: RadialGradient(
        center: Alignment.topLeft,
        radius: 1.15,
        colors: [
          dark ? const Color(0xFF3C2433) : const Color(0xFFFFE3EE),
          colors.background,
        ],
      ),
    );
    final content = ComponentTheme<ScaffoldTheme>(
      data: const ScaffoldTheme(backgroundColor: Colors.transparent),
      child: CupertinoTheme(
        data: CupertinoTheme.of(context).copyWith(
          scaffoldBackgroundColor: Colors.transparent,
          barBackgroundColor: Colors.transparent,
        ),
        child: child,
      ),
    );
    final inset = DesktopPageInset.of(context);
    if (inset == 0) return DecoratedBox(decoration: decoration, child: content);
    // Draw the route's opaque backing from the same origin as the shell so
    // it meets the sidebar with no seam, including after a page transition.
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          left: -inset,
          child: DecoratedBox(decoration: decoration),
        ),
        content,
      ],
    );
  }
}

/// The horizontal offset of the navigator pane from the desktop shell origin.
class DesktopPageInset extends InheritedWidget {
  const DesktopPageInset({super.key, required this.left, required super.child});

  final double left;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DesktopPageInset>()?.left ?? 0;

  @override
  bool updateShouldNotify(DesktopPageInset oldWidget) => left != oldWidget.left;
}
