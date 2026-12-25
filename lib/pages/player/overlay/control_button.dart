import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class ControlButton extends StatelessWidget {
  final Widget icon;
  final String label;
  final VoidCallback? onTap;
  final bool filled;
  final double diameter;
  const ControlButton({
    super.key,
    required this.icon,
    this.label = '',
    this.onTap,
    this.filled = false,
    this.diameter = 44,
  });

  @override
  Widget build(BuildContext context) => glass.GlassButton.custom(
    label: label,
    onTap: onTap ?? () {},
    enabled: onTap != null,
    width: diameter,
    height: diameter,
    shape: const glass.LiquidOval(),
    // Toolbar icons share the glass behind them instead of sampling it again.
    useOwnLayer: filled,
    style: filled
        ? glass.GlassButtonStyle.filled
        : glass.GlassButtonStyle.transparent,
    tintColor: filled ? const Color(0x20FFFFFF) : null,
    child: Center(
      child: IconTheme.merge(
        data: const IconThemeData(color: Colors.white),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Colors.white),
          child: icon,
        ),
      ),
    ),
  );
}
