import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Scroll at large text sizes instead of squeezing labels or reducing hit areas.
class PetalFilters<T> extends StatelessWidget {
  const PetalFilters({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.padding = EdgeInsets.zero,
    this.keyFor,
  });

  final Map<T, String> options;
  final T value;
  final ValueChanged<T>? onChanged;
  final EdgeInsets padding;
  final Key Function(T)? keyFor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final height = (MediaQuery.textScalerOf(context).scale(14) * 1.4 + 20)
        .clamp(44.0, double.infinity);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        spacing: 6,
        children: [
          for (final option in options.entries)
            Builder(
              builder: (anchor) {
                final selected = value == option.key;
                return glass.GlassButton.custom(
                  key: keyFor?.call(option.key),
                  label: option.value,
                  height: height,
                  useOwnLayer: true,
                  isSelected: selected,
                  enabled: onChanged != null,
                  shape: glass.LiquidRoundedSuperellipse(
                    borderRadius: height / 2,
                  ),
                  style: selected
                      ? glass.GlassButtonStyle.prominent
                      : glass.GlassButtonStyle.filled,
                  tintColor: selected ? colors.primary : null,
                  onTap: () {
                    if (onChanged == null) return;
                    Scrollable.of(anchor).position.ensureVisible(
                      anchor.findRenderObject()!,
                      alignment: .5,
                      curve: Curves.easeOutCubic,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                    );
                    if (!selected) onChanged!(option.key);
                  },
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: options.length > 4 ? 10 : 14,
                    ),
                    child: Text(
                      option.value,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? colors.primaryForeground
                            : colors.foreground,
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
