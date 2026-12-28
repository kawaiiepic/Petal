import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';

/// iOS takes the hardware decoder away while the app is covered, e.g. by the
/// notification shade. mpv then moves to software decoding in the middle of a
/// scene, with grey or smeared frames and slow playback, until the video is
/// reopened. Rebuild the decoder as soon as the app returns, and check that it
/// is still using hardware afterwards.
class DecoderRecovery with WidgetsBindingObserver {
  DecoderRecovery({
    required this.get,
    required this.set,
    required this.playing,
  });

  static DecoderRecovery? forPlayer(Player player) {
    final native = player.platform;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS || native is! NativePlayer) {
      return null;
    }
    return DecoderRecovery(get: native.getProperty, set: native.setProperty,
      playing: () => player.state.playing);
  }

  static const _poll = Duration(milliseconds: 500);
  static const _polls = 12;
  static const _maxRestarts = 3;
  static const _fallback = 'vd-lavc-software-fallback';

  final Future<String> Function(String) get;
  final Future<void> Function(String, String) set;
  final bool Function() playing;
  String? _path;
  bool _hadHardware = false;
  bool _left = false;
  bool _suspended = false;
  bool _pending = false;
  Future<void> _noted = Future.value();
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
      unawaited(_check(++_generation).catchError((Object _) {}));
      return;
    }
    if (state == AppLifecycleState.paused) _suspended = true;
    if (_left) return;
    _left = true;
    _generation++;
    _noted = _noteDecoder().catchError((Object _) {});
  }

  /// A paused video only finds out that its decoder is gone once it continues.
  void onPlaying() {
    if (!_pending || _left) return;
    unawaited(_check(++_generation).catchError((Object _) {}));
  }

  /// Remember hardware decoding for the whole file. Leaving again after the
  /// decoder was lost must not make software decoding look normal.
  Future<void> _noteDecoder() async {
    final path = await get('path');
    if (path != _path) {
      _path = path;
      _hadHardware = false;
    }
    final mode = await get('hwdec-current');
    if (mode.isNotEmpty && mode != 'no') _hadHardware = true;
  }

  Future<void> _check(int generation) async {
    bool current() => generation == _generation;
    await _noted;
    if (!current()) return;
    if (!_hadHardware || await get('path') != _path) {
      _pending = false;
      return;
    }
    var restarts = 0;
    if (_suspended) {
      // The old session is dead even if mpv has not noticed yet.
      _suspended = false;
      restarts++;
      await _restart();
    }
    for (var i = 0; i < _polls; i++) {
      await Future<void>.delayed(_poll);
      if (!current() || await get('path') != _path) return;
      if (await get('hwdec-current') != 'no') continue;
      if (restarts == _maxRestarts) break;
      restarts++;
      await _restart();
    }
    // While paused, look again when playback continues.
    if (current() && playing()) _pending = false;
  }

  Future<void> _restart() async {
    final mode = await get('hwdec');
    if (mode.isEmpty || mode == 'no') return;
    final fallback = await get(_fallback);
    // The new decoder first sees the rest of the current scene, which it cannot
    // decode, before mpv seeks back to a keyframe. By default three such frames
    // are enough to give up on hardware.
    await set(_fallback, '1000');
    // Only a changed value makes mpv rebuild the decoder and seek to the same
    // frame. The repeated entry has the same meaning, without a detour through
    // software decoding.
    await set('hwdec', mode == 'auto,auto' ? 'auto' : 'auto,auto');
    // The running decoder keeps the higher limit; files opened later do not.
    await set(_fallback, fallback.isEmpty ? '3' : fallback);
  }
}
