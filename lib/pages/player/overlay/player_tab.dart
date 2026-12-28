import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// A labelled glass capsule below the scrubber, such as Info or Episodes.
class PlayerTab extends StatelessWidget {
  const PlayerTab({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => glass.GlassButton.custom(
    label: label,
    onTap: onTap,
    height: 44,
    useOwnLayer: true,
    shape: const glass.LiquidRoundedRectangle(borderRadius: 22),
    style: glass.GlassButtonStyle.filled,
    tintColor: const Color(0x20FFFFFF),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
