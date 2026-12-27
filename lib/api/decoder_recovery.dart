import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';

/// iOS can take the hardware decoder away while the app is covered, e.g. by the
/// notification shade. mpv then stays on software decoding, with slow playback
/// and different colors, or keeps dropping frames, until the video is reopened. After the app returns, look for either
/// and restart the decoder at the current position.
class DecoderRecovery with WidgetsBindingObserver {
  DecoderRecovery({
    required this.get,
    required this.set,
    required this.playing,
    this.window = const Duration(seconds: 2),
  });

  static DecoderRecovery? forPlayer(Player player) {
    final native = player.platform;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS || native is! NativePlayer) {
      return null;
    }
    return DecoderRecovery(get: native.getProperty, set: native.setProperty,
      playing: () => player.state.playing);
  }

  static const _windows = 3;
  static const _pollsPerWindow = 4;
  // Dropped frames in one window that count as visible stutter.
  static const _maxDrops = 10;
  static const _maxDesync = .3;

  final Future<String> Function(String) get;
  final Future<void> Function(String, String) set;
  final bool Function() playing;
  final Duration window;
  bool _hadHardware = false;
  bool _left = false;
  bool _pending = false;
  int _generation = 0;

  void start() => WidgetsBinding.instance.addObserver(this);

  void dispose() {
    _generation++;
    _pending = false;
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_left) return;
      _left = false;
      _pending = true;
      onPlaying();
    } else if (!_left) {
      _left = true;
      _generation++;
      unawaited(_noteDecoder());
    }
  }

  /// Playback may stay paused after returning, so the check waits for it.
  void onPlaying() {
    if (!_pending || !playing()) return;
    _pending = false;
    unawaited(_check(++_generation).catchError((Object _) {}));
  }

  Future<void> _noteDecoder() async {
    try {
      _hadHardware = _isHardware(await get('hwdec-current'));
    } catch (_) {}
  }

  static bool _isHardware(String value) => value.isNotEmpty && value != 'no';

  Future<int> _drops() async {
    var total = 0;
    for (final name in const ['frame-drop-count', 'decoder-frame-drop-count']) {
      total += int.tryParse(await get(name)) ?? 0;
    }
    return total;
  }

  Future<void> _check(int generation) async {
    bool current() => generation == _generation;
    var strikes = 0;
    var drops = await _drops();
    // A lost decoder also shifts the colors, so look for it more often than for
    // stutter, which needs a longer sample.
    for (var poll = 0; poll <= _windows * _pollsPerWindow; poll++) {
      if (poll > 0) await Future<void>.delayed(window ~/ _pollsPerWindow);
      if (!current()) return;
      if (!playing()) {
        _pending = true;
        return;
      }
      final lost = _hadHardware && (await get('hwdec-current')) == 'no';
      if (poll > 0 && poll % _pollsPerWindow == 0) {
        final next = await _drops();
        final desync = (double.tryParse(await get('avsync')) ?? 0).abs();
        // The first moments after returning may legitimately drop a few frames.
        strikes = next - drops >= _maxDrops || desync > _maxDesync ? strikes + 1 : 0;
        drops = next;
      }
      if (!current()) return;
      if (lost || strikes >= 2) return _restart(current);
    }
  }

  Future<void> _restart(bool Function() current) async {
    final mode = await get('hwdec');
    if (!current() || mode.isEmpty || mode == 'no') return;
    // Changing hwdec makes mpv rebuild the decoder and seek to the same frame.
    try {
      await set('hwdec', 'no');
    } finally {
      await set('hwdec', mode);
    }
  }
}
