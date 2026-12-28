import 'package:flutter/widgets.dart';

/// A local cover for a title whose name already appears beside its artwork.
class PosterMonogram extends StatelessWidget {
  const PosterMonogram({super.key, required this.title});

  final String title;

  static const _inks = [
    Color(0xFF4C5A6E),
    Color(0xFF5B5470),
    Color(0xFF6E5650),
    Color(0xFF465983),
    Color(0xFF4B6462),
  ];

  @override
  Widget build(BuildContext context) {
    final name = title.split(' · ').first.trim();
    final words = name.split(RegExp(r'\s+')).where((word) => word.isNotEmpty);
    final initials = words
        .take(2)
        .map((word) => word.characters.first)
        .join()
        .toUpperCase();
    final ink = _inks[name.hashCode % _inks.length];
    return Semantics(
      label: 'Artwork unavailable',
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-.7, -.8),
              radius: 1.65,
              colors: [
                Color.lerp(ink, const Color(0xFFB9C2D0), .46)!,
                ink,
                const Color(0xFF15171B),
              ],
              stops: const [0, .44, 1],
            ),
          ),
          child: Center(
            child: FractionallySizedBox(
              widthFactor: .62,
              heightFactor: .38,
              child: FittedBox(
                child: Text(
                  initials.isEmpty ? '•' : initials,
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(
                    inherit: false,
                    color: Color(0xFFF5F5F7),
                    fontWeight: FontWeight.w800,
                    fontSize: 40,
                    letterSpacing: -1.5,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
