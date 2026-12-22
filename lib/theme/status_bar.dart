import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Use the surface under the clock, even when Petal overrides system appearance.
/// Nested regions take precedence while a dark hero or player covers the top.
class PetalStatusBar extends StatelessWidget {
  const PetalStatusBar({
    super.key,
    required this.brightness,
    required this.child,
  });

  final Brightness brightness;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle(
      statusBarBrightness: brightness,
      statusBarIconBrightness: brightness == Brightness.dark
          ? Brightness.light
          : Brightness.dark,
    ),
    child: child,
  );
}
