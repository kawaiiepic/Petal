import 'dart:async';

/// Native decoders can report errors while falling back to software playback.
/// Only interrupt playback if the clock is still stalled after the fallback.
class PlaybackErrorGuard {
  Timer? _pending, _buffering;

  /// Some network failures never produce a decoder error. Do not poll while
  /// playing normally, or treat a deliberately paused clock as a stall.
  void watchBuffer({
    required bool Function() waiting,
    required Duration Function() position,
    required void Function() onStalled,
  }) {
    if (!waiting()) {
      _buffering?.cancel();
      _buffering = null;
      return;
    }
    if (_buffering != null) return;
    final start = position();
    _buffering = Timer(const Duration(seconds: 25), () {
      _buffering = null;
      if (!waiting()) return;
      if (position() == start) {
        onStalled();
      } else {
        watchBuffer(waiting: waiting, position: position, onStalled: onStalled);
      }
    });
  }

  // libmpv reports a missing audio output even when video is playable.
  static bool isAudioOutputWarning(String message) =>
      message.toLowerCase().contains('audio device -> no sound');

  void check({
    required Duration Function() position,
    required bool Function() completed,
    required void Function() onStalled,
  }) {
    if (_pending != null) return;
    final start = position();
    _pending = Timer(const Duration(milliseconds: 1500), () {
      _pending = null;
      if (!completed() && position() <= start) onStalled();
    });
  }

  void cancel() {
    _buffering?.cancel();
    _buffering = null;
    _pending?.cancel();
    _pending = null;
  }
}
