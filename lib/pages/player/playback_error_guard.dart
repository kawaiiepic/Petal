import 'dart:async';

/// Native decoders can report errors while falling back to software playback.
/// Only interrupt playback if the clock is still stalled after the fallback.
class PlaybackErrorGuard {
  Timer? _pending;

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
    _pending?.cancel();
    _pending = null;
  }
}
