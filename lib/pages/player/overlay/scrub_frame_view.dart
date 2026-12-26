import 'dart:typed_data';

import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Covers the video with the frame at the dragged position.
class ScrubFrameView extends StatelessWidget {
  final ValueNotifier<Uint8List?> frame;
  const ScrubFrameView({super.key, required this.frame});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: ValueListenableBuilder<Uint8List?>(
        valueListenable: frame,
        builder: (_, bytes, _) => bytes == null
            ? const SizedBox.shrink()
            : ColoredBox(
                color: Colors.black,
                child: Image.memory(bytes, fit: BoxFit.contain,
                  width: double.infinity, height: double.infinity,
                  gaplessPlayback: true, excludeFromSemantics: true,
                  filterQuality: FilterQuality.medium),
              ),
      ),
    ),
  );
}
