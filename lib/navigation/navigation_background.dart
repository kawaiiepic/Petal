import 'package:petal/navigation/tv_layout.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class NavigationBackground extends StatelessWidget {
  const NavigationBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.background,
        gradient: TvLayout.isCompact(context)
            ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [dark ? const Color(0xFF15171B) : colors.secondary, colors.background])
            : RadialGradient(center: Alignment.topLeft, radius: 1.15,
                colors: [dark ? const Color(0xFF263342) : const Color(0xFFDCE8F6), colors.background]),
      ),
      child: child,
    );
  }
}
