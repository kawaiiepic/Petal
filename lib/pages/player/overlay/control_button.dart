import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class ControlButton extends StatelessWidget {
  final Widget icon;
  final String label;
  final VoidCallback? onTap;
  final bool filled;
  final double padding;
  const ControlButton({
    super.key,
    required this.icon,
    this.label = '',
    this.onTap,
    this.filled = false,
    this.padding = 8,
  });

  @override
  Widget build(BuildContext context) => glass.GlassButton.custom(
    label: label,
    onTap: onTap ?? () {},
    enabled: onTap != null,
    useOwnLayer: true,
    tintColor: filled ? const Color(0x990B0B10) : null,
    style: filled
        ? glass.GlassButtonStyle.filled
        : glass.GlassButtonStyle.transparent,
    shape: const glass.LiquidRoundedRectangle(borderRadius: 32),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: IconTheme.merge(
            data: const IconThemeData(color: Colors.white),
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: Colors.white),
              child: icon,
            ),
          ),
        ),
      ),
    ),
  );
}
