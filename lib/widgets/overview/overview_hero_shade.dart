import 'package:flutter/widgets.dart';

/// Retain contrast behind the title and glass actions on bright artwork.
class OverviewHeroShade extends StatelessWidget {
  const OverviewHeroShade({super.key});

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0xCF08090C), Color(0x6108090C), Color(0x0008090C)],
          stops: [0, .42, .83],
        ),
      ),
    ),
  );
}
