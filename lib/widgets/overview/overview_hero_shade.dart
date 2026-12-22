import 'package:flutter/widgets.dart';

/// Retain contrast behind the title and glass actions on bright artwork.
class OverviewHeroShade extends StatelessWidget {
  const OverviewHeroShade({super.key});

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0xE508090C), Color(0x8808090C), Color(0x0008090C)],
          stops: [0, .52, 1],
        ),
      ),
    ),
  );
}
