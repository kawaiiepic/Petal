import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Tracks hover and keyboard focus for a browsable item and scales it up while
/// either is active. Arrow keys move between items; Enter or a gamepad's A
/// button opens one.
class FocusLift extends StatefulWidget {
  const FocusLift({
    super.key,
    required this.builder,
    this.onTap,
    this.scale = 1.05,
  });

  final Widget Function(BuildContext context, bool lifted) builder;
  final VoidCallback? onTap;
  final double scale;

  static Duration durationOf(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 220);

  @override
  State<FocusLift> createState() => _FocusLiftState();
}

class _FocusLiftState extends State<FocusLift> {
  static const _shortcuts = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.gameButtonA): ActivateIntent(),
  };

  bool _hovered = false;
  bool _focused = false;

  void _onFocusHighlight(bool focused) {
    setState(() => _focused = focused);
    if (!focused) return;
    // Bring the whole row into view, not only the item's nearest edge.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_focused) return;
      Scrollable.ensureVisible(
        context,
        alignment: .5,
        duration: FocusLift.durationOf(context),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final lifted = _hovered || _focused;
    return FocusableActionDetector(
      enabled: widget.onTap != null,
      shortcuts: _shortcuts,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      onShowFocusHighlight: _onFocusHighlight,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: lifted ? widget.scale : 1,
            duration: FocusLift.durationOf(context),
            curve: Curves.easeOutCubic,
            child: widget.builder(context, lifted),
          ),
        ),
      ),
    );
  }
}
