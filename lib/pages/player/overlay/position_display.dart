import 'dart:async';

import 'package:media_kit/media_kit.dart';
import 'package:petal/utils/media_formatting.dart';
import 'package:rxdart/rxdart.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class PositionDisplay extends StatefulWidget {
  final Player player;
  final bool visible;
  const PositionDisplay({
    super.key,
    required this.player,
    required this.visible,
  });

  @override
  State<PositionDisplay> createState() => _PositionDisplayState();
}

class _PositionDisplayState extends State<PositionDisplay> {
  late Duration _position = widget.player.state.position;
  StreamSubscription<Duration>? _sub;
  StreamSubscription<Duration>? _durationSub;

  @override
  void initState() {
    super.initState();
    _durationSub = widget.player.stream.duration.listen((_) {
      if (mounted && widget.visible) setState(() {});
    });
    _sub = widget.player.stream.position
        .throttleTime(const Duration(milliseconds: 250), trailing: true)
        .listen(_onPosition);
  }

  void _onPosition(Duration position) {
    _position = position;
    if (widget.visible && mounted) {
      setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant PositionDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _durationSub?.cancel();
    super.dispose();
  }

  Duration get _remaining => widget.player.state.duration - _position;

  // Fixed-width digits keep the times still while they count.
  static const _style = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: Color(0xD9FFFFFF),
    fontFeatures: [FontFeature.tabularFigures()],
  );

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(MediaFormatting.fmt(_position), style: _style),
        if (_remaining > Duration.zero)
          Text('-${MediaFormatting.fmt(_remaining)}', style: _style),
      ],
    ),
  );
}
