import 'package:flutter/widgets.dart';

/// A local cover for a title whose name already appears beside its artwork.
class PosterMonogram extends StatelessWidget {
  const PosterMonogram({super.key, required this.title});

  final String title;

  static const _inks = [
    Color(0xFF873D61),
    Color(0xFF684B84),
    Color(0xFF985149),
    Color(0xFF465983),
    Color(0xFF854070),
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
                Color.lerp(ink, const Color(0xFFFF8EB9), .46)!,
                ink,
                const Color(0xFF231A30),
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
                    color: Color(0xFFFFEDF4),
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
