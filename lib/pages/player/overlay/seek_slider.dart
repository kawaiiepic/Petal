import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/pages/player/overlay/seek_buffer_track.dart';

import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:media_kit/media_kit.dart';
import 'package:petal/utils/media_formatting.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class SeekSlider extends StatefulWidget {
  final Player player;
  final bool visible;
  final ValueNotifier<List<Duration>>? commentMarkers;
  const SeekSlider({
    super.key,
    required this.player,
    required this.visible,
    this.commentMarkers,
  });

  @override
  State<SeekSlider> createState() => _SeekSliderState();
}

class _SeekSliderState extends State<SeekSlider>
    with SingleTickerProviderStateMixin {
  double? _dragValue;
  bool _isDragging = false;
  bool _seeking = false;
  bool _seekFailed = false;
  int _seekGeneration = 0;
  Duration _syncedPosition = Duration.zero;
  Duration _interpolatedPosition = Duration.zero;
  Duration _buffer = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  bool _buffering = false;
  double _rate = 1;
  final Stopwatch _stopwatch = Stopwatch();
  late final Ticker _ticker;
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _attachPlayer();
  }

  void _attachPlayer() {
    final state = widget.player.state;
    _duration = state.duration;
    _buffer = state.buffer;
    _playing = state.playing;
    _buffering = state.buffering;
    _rate = state.rate;
    _resync(state.position);
    _subscriptions.addAll([
      widget.player.stream.position.listen((position) {
        // Keep the drag/seek preview until its command finishes. Native updates
        // are not throttled, so an old position cannot mask the seek result.
        if (!_isDragging && !_seeking) _resync(position);
        _redraw();
      }),
      widget.player.stream.buffer.listen((buffer) {
        _buffer = buffer;
        _redraw();
      }),
      widget.player.stream.duration.listen((duration) {
        _duration = duration;
        _redraw();
      }),
      widget.player.stream.playing.listen((playing) {
        _playing = playing;
        if (!_isDragging && !_seeking) _resync(widget.player.state.position);
        _updateTicker();
        _redraw();
      }),
      widget.player.stream.buffering.listen((buffering) {
        _buffering = buffering;
        if (!_isDragging && !_seeking) _resync(widget.player.state.position);
        _updateTicker();
        _redraw();
      }),
      widget.player.stream.rate.listen((rate) {
        _rate = rate;
        if (!_isDragging && !_seeking) _resync(widget.player.state.position);
        _redraw();
      }),
    ]);
    _updateTicker();
  }

  void _redraw() {
    if (mounted && widget.visible) setState(() {});
  }

  void _updateTicker() {
    final advance =
        widget.visible && _playing && !_buffering && !_isDragging && !_seeking;
    if (advance && !_ticker.isActive) _ticker.start();
    if (!advance && _ticker.isActive) _ticker.stop();
  }

  void _resync(Duration position) {
    _syncedPosition = position;
    _interpolatedPosition = position;
    _stopwatch
      ..reset()
      ..start();
  }

  void _onTick(Duration elapsed) {
    var next = _syncedPosition + _stopwatch.elapsed * _rate;
    if (_duration > Duration.zero && next > _duration) next = _duration;
    _interpolatedPosition = next;
    _redraw();
  }

  void _cancelDrag() {
    if (!_isDragging) return;
    setState(() {
      _isDragging = false;
      _dragValue = null;
      _resync(widget.player.state.position);
    });
    _updateTicker();
  }

  Future<void> _finishDrag(double value) async {
    if (!_isDragging || _duration <= Duration.zero || !value.isFinite) {
      _cancelDrag();
      return;
    }
    final player = widget.player;
    final generation = ++_seekGeneration;
    final target = Duration(
      microseconds: (_duration.inMicroseconds * value.clamp(0.0, 1.0)).round(),
    );
    setState(() {
      _isDragging = false;
      _dragValue = null;
      _seeking = true;
      _seekFailed = false;
      _resync(target);
    });
    _updateTicker();
    var failed = false;
    try {
      await player.seek(target);
    } catch (_) {
      failed = true;
    }
    if (!mounted || generation != _seekGeneration) return;
    setState(() {
      _seeking = false;
      _seekFailed = failed;
      // Command completion is not proof that video has buffered there. Resume
      // displaying the actual native position instead of inventing playback.
      _resync(player.state.position);
    });
    _updateTicker();
  }

  @override
  void didUpdateWidget(covariant SeekSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player != widget.player) {
      _seekGeneration++;
      for (final sub in _subscriptions) {
        sub.cancel();
      }
      _subscriptions.clear();
      _isDragging = _seeking = _seekFailed = false;
      _dragValue = null;
      _attachPlayer();
    } else if (widget.visible != oldWidget.visible) {
      if (widget.visible && !_isDragging && !_seeking)
        _resync(widget.player.state.position);
      _updateTicker();
    }
  }

  @override
  void dispose() {
    _seekGeneration++;
    _ticker.dispose();
    _stopwatch.stop();
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = _duration;
    final ready = duration > Duration.zero;
    final live = ready
        ? (_interpolatedPosition.inMicroseconds / duration.inMicroseconds)
              .clamp(0.0, 1.0)
        : 0.0;
    final buffered = ready
        ? (_buffer.inMicroseconds / duration.inMicroseconds).clamp(0.0, 1.0)
        : 0.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Listener(
          onPointerUp: (_) {
            // Commit the last pointer update after gesture dispatch.
            scheduleMicrotask(() {
              if (mounted && _isDragging) _finishDrag(_dragValue ?? live);
            });
          },
          onPointerCancel: (_) => _cancelDrag(),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(child: SeekBufferTrack(fraction: buffered)),
              LayoutBuilder(
                builder: (context, bounds) {
                  const thumbRadius = 10.0;
                  return GestureDetector(
                    onTapUp: !ready
                        ? null
                        : (tap) {
                            final width = bounds.maxWidth - 2 * thumbRadius;
                            if (width <= 0) return;
                            final x =
                                ((tap.localPosition.dx - thumbRadius) / width)
                                    .clamp(0.0, 1.0);
                            _isDragging = true;
                            _finishDrag(
                              Directionality.of(context) == TextDirection.rtl
                                  ? 1 - x
                                  : x,
                            );
                          },
                    child: glass.GlassSlider(
                      value: _dragValue ?? live,
                      thumbRadius: thumbRadius,
                      label: 'Playback position',
                      useOwnLayer: true,
                      activeColor: const Color(0xFFFF80AC),
                      inactiveColor: Colors.transparent,
                      onChangeStart: !ready
                          ? null
                          : (value) {
                              setState(() {
                                _isDragging = true;
                                _dragValue = value;
                              });
                              _updateTicker();
                            },
                      onChanged: !ready
                          ? null
                          : (value) {
                              if (!_isDragging) {
                                // Accessibility adjustments arrive without a drag gesture.
                                _isDragging = true;
                                _finishDrag(value);
                                return;
                              }
                              setState(() => _dragValue = value);
                            },
                      onChangeEnd: !ready
                          ? null
                          : (value) => _finishDrag(_dragValue ?? value),
                    ),
                  );
                },
              ),
              if (_isDragging && _dragValue != null)
                Positioned(
                  bottom: 0,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xEE16151B),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal:12,vertical:5),
                        child: Text(MediaFormatting.fmt(duration * _dragValue!),
                          style:const TextStyle(color:Colors.white,fontSize:15,fontWeight:FontWeight.w600)),
                      ),
                    ),
                  ),
                ),
              if (ready && widget.commentMarkers != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ValueListenableBuilder<List<Duration>>(
                      valueListenable: widget.commentMarkers!,
                      builder: (context, markers, _) =>
                          _CommentMarkers(duration: duration, markers: markers),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_seekFailed)
          const Text(
            'Could not seek. Try again.',
            style: TextStyle(fontSize: 12),
          ),
      ],
    );
  }
}

/// Small dots on the seek track. They never intercept scrubbing gestures.
class _CommentMarkers extends StatelessWidget {
  final Duration duration;
  final List<Duration> markers;
  const _CommentMarkers({required this.duration, required this.markers});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (markers.isEmpty || duration <= Duration.zero)
      return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: theme.density.baseGap * theme.scaling * .5,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final markerWidth = 3.0 * theme.scaling;
          final markerHeight = 8.0 * theme.scaling;
          final width = constraints.maxWidth;
          if (width <= markerWidth) return const SizedBox.shrink();
          final positions = <int>{};
          for (final marker in markers) {
            if (marker < Duration.zero || marker > duration) continue;
            final x =
                marker.inMicroseconds /
                duration.inMicroseconds *
                (width - markerWidth);
            positions.add((x / markerWidth).round());
          }
          return Stack(
            children: [
              for (final position in positions)
                Positioned(
                  left: (position * markerWidth)
                      .clamp(0.0, width - markerWidth)
                      .toDouble(),
                  top: (constraints.maxHeight - markerHeight) / 2,
                  child: Container(
                    width: markerWidth,
                    height: markerHeight,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFB86B),
                      border: Border.all(
                        color: Colors.black.withValues(alpha: .6),
                        width: .5,
                      ),
                      borderRadius: BorderRadius.circular(.5),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
