import 'dart:math' as math;
import 'dart:typed_data';

import 'package:petal/utils/media_formatting.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Time and, once loaded, a picture above the hovered part of the seek bar.
class SeekPreviewCard extends StatelessWidget {
  final double fraction;
  final Duration time;
  final Uint8List? frame;
  const SeekPreviewCard({super.key, required this.fraction, required this.time, this.frame});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(builder: (context, bounds) {
      final width = frame == null ? 76.0 : math.min(208.0, bounds.maxWidth);
      final rtl = Directionality.of(context) == TextDirection.rtl;
      final center = 10 + (bounds.maxWidth - 20) * (rtl ? 1 - fraction : fraction);
      final left = (center - width / 2)
          .clamp(0.0, math.max(0.0, bounds.maxWidth - width)).toDouble();
      final label = Text(MediaFormatting.fmt(time), textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600));
      return Align(
        alignment: Alignment.bottomLeft,
        heightFactor: 1,
        child: Transform.translate(
          offset: Offset(left, 0),
          child: SizedBox(
            width: width,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xEE16151B), borderRadius: BorderRadius.circular(10)),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Column(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
                  if (frame case final bytes?)
                    ClipRRect(borderRadius: BorderRadius.circular(7),
                      child: Image.memory(bytes, width: width - 8, height: 112,
                        fit: BoxFit.cover, gaplessPlayback: true, excludeFromSemantics: true)),
                  label,
                ]),
              ),
            ),
          ),
        ),
      );
    }),
  );
}
