import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/pages/player/overlay/seek_buffer_track.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:media_kit/media_kit.dart';
import 'package:petal/api/playback_preferences.dart';
import 'package:petal/api/seek_preview.dart';
import 'package:petal/pages/player/overlay/seek_preview_card.dart';
import 'package:petal/utils/media_formatting.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class SeekSlider extends StatefulWidget {
  final Player player;
  final bool visible;
  final ValueNotifier<List<Duration>>? commentMarkers;

  /// Receives the frame to show over the whole video while dragging.
  final ValueNotifier<Uint8List?>? scrubFrame;

  @visibleForTesting
  static SeekPreview Function(String url) createPreview = SeekPreview.new;
  const SeekSlider({
    super.key,
    required this.player,
    required this.visible,
    this.commentMarkers,
    this.scrubFrame,
  });

  @override
  State<SeekSlider> createState() => _SeekSliderState();
}

class _SeekSliderState extends State<SeekSlider> {
  double? _dragValue;
  bool _isDragging = false;
  bool _seekFailed = false;
  int _seekGeneration = 0;
  Duration? _seekTarget;
  Duration get _duration => widget.player.state.duration;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  SeekPreview? _preview;
  Timer? _previewTimer, _restTimer;
  late final AppLifecycleListener _lifecycle;
  double? _hover;

  bool get _previews =>
      SeekPreview.supported && PlaybackPreferences.instance.seekPreviews;

  void _hovered(double? fraction) {
    if (!_previews || _duration <= Duration.zero) return;
    // The pointer can leave the bar while it is still dragging the thumb.
    if (fraction == null && _isDragging) return;
    setState(() => _hover = fraction);
    if (fraction == null) {
      _previewTimer?.cancel();
      _warmPreview();
      return;
    }
    _warmPreview();
    if (_isDragging) {
      _previewTimer?.cancel();
      _requestPreview();
    } else if (!(_previewTimer?.isActive ?? false)) {
      // Keep loading while the pointer moves instead of waiting for it to stop.
      _previewTimer = Timer(const Duration(milliseconds: 60), _requestPreview);
    }
  }

  /// Connects early, then releases the second player after a quiet spell.
  void _warmPreview() {
    final playlist = widget.player.state.playlist;
    if (!_previews || _duration <= Duration.zero || playlist.medias.isEmpty) return;
    final url = playlist.medias[playlist.index].uri;
    if (_preview?.url != url) {
      _preview?.dispose();
      _preview = SeekSlider.createPreview(url);
    }
    _preview!.warm();
    _restTimer?.cancel();
    _restTimer = Timer(SeekPreview.idle, () => _preview?.rest());
  }

  void _requestPreview() {
    final fraction = _hover;
    if (!mounted || fraction == null) return;
    _preview?.request(_duration * fraction, () {
      if (!mounted) return;
      setState(() {});
      _showScrubFrame();
    });
    _showScrubFrame();
  }

  void _showScrubFrame() {
    final fraction = _hover;
    if (!_isDragging || fraction == null) return;
    // Keep the previous picture until one near the new position arrives.
    final frame = _preview?.near(_duration * fraction);
    if (frame != null) widget.scrubFrame?.value = frame;
  }

  /// Hold the picture until the main video has caught up with the seek.
  Future<void> _releaseScrubFrame(int generation) async {
    if (widget.scrubFrame?.value == null) return;
    final player = widget.player;
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (mounted && player.state.buffering) {
      await player.stream.buffering
          .firstWhere((buffering) => !buffering)
          .timeout(const Duration(seconds: 5), onTimeout: () => false)
          .catchError((Object _) => false);
    }
    if (mounted && !_isDragging && generation == _seekGeneration)
      widget.scrubFrame?.value = null;
  }

  double _fraction(double x) {
    final width = (context.findRenderObject() as RenderBox).size.width - 20;
    if (width <= 0) return 0;
    final value = ((x - 10) / width).clamp(0.0, 1.0);
    return Directionality.of(context) == TextDirection.rtl ? 1 - value : value;
  }

  @override
  void initState() {
    super.initState();
    // Nothing can be dragged while the app is covered.
    _lifecycle = AppLifecycleListener(onHide: () => _preview?.rest());
    _attachPlayer();
  }

  void _attachPlayer() {
    // Follow the native clock instead of rebuilding the slider at display Hz.
    final stream = widget.player.stream;
    _subscriptions.addAll([
      stream.position.distinct().listen((_) {
        if (!_isDragging && _seekTarget == null) _redraw();
      }),
      stream.buffer.distinct().listen((_) => _redraw()),
      stream.duration.distinct().listen((_) => _redraw()),
    ]);
  }

  void _redraw() {
    if (mounted && widget.visible) setState(() {});
  }

  void _cancelDrag() {
    if (!_isDragging) return;
    setState(() {
      _isDragging = false;
      _dragValue = null;
      _hover = null;
    });
    widget.scrubFrame?.value = null;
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
      _hover = null;
      _seekTarget = target;
      _seekFailed = false;
    });
    var failed = false;
    try {
      await player.seek(target);
    } catch (_) {
      failed = true;
    }
    if (!mounted || generation != _seekGeneration) return;
    setState(() {
      _seekTarget = null;
      _seekFailed = failed;
    });
    unawaited(_releaseScrubFrame(generation));
  }

  @override
  void didUpdateWidget(covariant SeekSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Controls appearing mid-playback usually means a seek may follow.
    if (widget.visible && !oldWidget.visible &&
        widget.player.state.position > const Duration(seconds: 5)) _warmPreview();
    if (oldWidget.player != widget.player) {
      _seekGeneration++;
      for (final sub in _subscriptions) {
        sub.cancel();
      }
      _subscriptions.clear();
      _isDragging = _seekFailed = false;
      _seekTarget = null;
      _dragValue = null;
      _attachPlayer();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _previewTimer?.cancel();
    _restTimer?.cancel();
    _preview?.dispose();
    _seekGeneration++;
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = _duration;
    final position = _seekTarget ?? widget.player.state.position;
    final buffer = widget.player.state.buffer;
    final ready = duration > Duration.zero;
    final live = ready
        ? (position.inMicroseconds / duration.inMicroseconds)
              .clamp(0.0, 1.0)
        : 0.0;
    final buffered = ready
        ? (buffer.inMicroseconds / duration.inMicroseconds).clamp(0.0, 1.0)
        : 0.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MouseRegion(
          onHover: (event) => _hovered(_fraction(event.localPosition.dx)),
          onExit: (_) => _hovered(null),
          child: Listener(
          onPointerUp: (_) {
            // Commit the last pointer update after gesture dispatch.
            scheduleMicrotask(() {
              if (mounted && _isDragging) _finishDrag(_dragValue ?? live);
            });
          },
          onPointerCancel: (_) => _cancelDrag(),
          child: Stack(
            clipBehavior: Clip.none,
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
                      activeColor: const Color(0xFFFFFFFF),
                      inactiveColor: Colors.transparent,
                      onChangeStart: !ready
                          ? null
                          : (value) {
                              setState(() {
                                _isDragging = true;
                                _dragValue = value;
                              });
                              _hovered(value);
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
                              _hovered(value);
                            },
                      onChangeEnd: !ready
                          ? null
                          : (value) => _finishDrag(_dragValue ?? value),
                    ),
                  );
                },
              ),
              if (widget.visible && _previews && ready && _hover != null)
                Positioned(left: 0, right: 0, bottom: 38,
                  child: SeekPreviewCard(
                    fraction: _hover!, time: duration * _hover!,
                    // The whole video shows the frame while dragging.
                    frame: _isDragging && widget.scrubFrame != null
                        ? null
                        : _preview?.near(duration * _hover!),
                  ))
              else if (_isDragging && _dragValue != null)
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
        )),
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
