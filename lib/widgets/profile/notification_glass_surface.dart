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
  Widget build(BuildContext context) => glass.GlassContainer(
    useOwnLayer: true,
    clipBehavior: Clip.antiAlias,
    shape: glass.LiquidRoundedSuperellipse(borderRadius: radius),
    settings: glass.LiquidGlassSettings(
      glassColor: Theme.of(context).colorScheme.popover.withValues(alpha: .72),
      blur: 22,
    ),
    child: child,
  );
}
