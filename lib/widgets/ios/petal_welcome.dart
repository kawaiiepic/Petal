import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Keep the backdrop fixed while the keyboard resizes the sign-in form.
class PetalWelcome extends StatelessWidget {
  const PetalWelcome({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(-.35, -.4),
          radius: .95,
          colors: [
            Color.alphaBlend(const Color(0x30ed537c), colors.background),
            Color.alphaBlend(
              colors.primary.withValues(alpha: .08),
              colors.background,
            ),
            colors.background,
          ],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: true,
        child: SafeArea(child: Center(child: child)),
      ),
    );
  }
}
