import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class NotificationGlassSurface extends StatelessWidget {
  const NotificationGlassSurface({
    super.key,
    required this.child,
    required this.radius,
  });

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final light = colors.brightness == Brightness.light;
    return glass.GlassContainer(
      useOwnLayer: true,
      clipBehavior: Clip.antiAlias,
      shape: glass.LiquidRoundedSuperellipse(borderRadius: radius),
      settings: glass.LiquidGlassSettings(
        glassColor: colors.popover.withValues(alpha: light ? .92 : .78),
        blur: 22,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colors.primary.withValues(alpha: light ? .045 : .065),
              colors.popover.withValues(alpha: .15),
            ],
          ),
        ),
        child: child,
      ),
    );
  }
}
