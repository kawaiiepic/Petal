import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

/// Frames for the seek bar and full-size scrubbing, taken by a second muted
/// player. Repeated failures turn previews off for this source; they must never
/// affect the main player.
class SeekPreview {
  SeekPreview(this.url);
  final String url;
  static const step = Duration(seconds: 5);
  static const _keep = 120;

  /// Web playback has no second native player to take frames from.
  static bool get supported => !kIsWeb;

  /// How long an unused second player stays connected. Phones let go sooner to
  /// save battery and memory.
  static Duration get idle => const {
    TargetPlatform.android, TargetPlatform.iOS,
  }.contains(defaultTargetPlatform)
      ? const Duration(seconds: 30) : const Duration(minutes: 2);

  /// Shrinks frames to [_width] before they are copied out of the player.
  /// The Android and iOS builds of mpv leave out ffmpeg's scale filter, so this
  /// uses mpv's own format filter, which needs both dimensions.
  @visibleForTesting
  static String? shrink(int width, int height) {
    if (width <= _width || height <= 0) return null;
    final scaled = math.max(2, (_width * height / width / 2).round() * 2);
    return 'format=convert=yes:w=$_width:h=$scaled:dw=$_width:dh=$scaled';
  }

  static const _width = 640;

  final _frames = LinkedHashMap<int, Uint8List>();
  Player? _player;
  int? _wanted;
  bool _busy = false, _failed = false, _disposed = false;
  int _misses = 0, _failures = 0;
  void Function()? _onFrame;

  static int bucket(Duration at) => at.inSeconds ~/ step.inSeconds;

  /// The loaded frame closest to [at], within 30 seconds.
  Uint8List? near(Duration at) {
    final wanted = bucket(at);
    for (var distance = 0; distance <= 6; distance++) {
      final frame = _frames[wanted - distance] ?? _frames[wanted + distance];
      if (frame != null) return frame;
    }
    return null;
  }

  /// Connects ahead of the first request, which is the slowest part.
  void warm() {
    if (!_failed && !_disposed && !_busy && _player == null) unawaited(_run());
  }

  /// Loads the frame near [at]. Only the newest request is kept while busy.
  /// [onFrame] runs whenever a frame arrives.
  void request(Duration at, void Function() onFrame) {
    final wanted = bucket(at);
    if (_failed || _disposed) return;
    _onFrame = onFrame;
    if (_frames.containsKey(wanted)) {
      _wanted = null;
      return;
    }
    _wanted = wanted;
    if (!_busy) unawaited(_run());
  }

  Future<void> _run() async {
    _busy = true;
    try {
      final player = _player ??= await _open();
      final native = player.platform as NativePlayer;
      while (!_disposed && _wanted != null) {
        final target = _wanted!;
        _wanted = null;
        await player.seek(step * target);
        final settled = await _settled(native);
        if (_disposed) return;
        if (!settled && _wanted != null) continue;
        final frame = settled ? await player.screenshot() : null;
        if (_disposed) return;
        if (frame == null || frame.isEmpty) {
          if (++_misses >= 3) throw StateError('No preview frames');
          continue;
        }
        _misses = 0;
        _frames[target] = frame;
        if (_frames.length > _keep) _frames.remove(_frames.keys.first);
        _onFrame?.call();
      }
    } catch (_) {
      _failed = ++_failures >= 2;
      _misses = 0;
      _close();
    } finally {
      _busy = false;
    }
  }

  Future<Player> _open() async {
    final player = Player(
      configuration: const PlayerConfiguration(
        muted: true, bufferSize: 4 * 1024 * 1024, vo: 'null',
        // The main player owns the audio session.
        iosManageAudioSession: false,
      ),
    );
    try {
      final native = player.platform as NativePlayer;
      for (final (name, value) in const [
        ('ao', 'null'), ('vid', 'auto'), ('aid', 'no'), ('sid', 'no'), ('hwdec', 'no'),
        ('hr-seek', 'no'), ('cache-on-disk', 'no'),
        ('vd-lavc-threads', '2'), ('vd-lavc-skiploopfilter', 'all'),
        ('cache-secs', '2'), ('demuxer-readahead-secs', '1'),
      ]) {
        await native.setProperty(name, value);
      }
      await player.open(Media(url), play: false);
      await native.setProperty('vid', 'auto');
      await native.setProperty('aid', 'no');
      await native.setProperty('sid', 'no');
      await player.stream.duration
          .startWithCurrent(player.state.duration)
          .firstWhere((d) => d > Duration.zero)
          .timeout(const Duration(seconds: 15));
      final (width, height) = await _dimensions(native);
      if (_disposed) throw StateError('Closed');
      final filter = shrink(width, height);
      if (filter != null) await native.setProperty('vf', filter);
      return player;
    } catch (_) {
      unawaited(player.dispose());
      rethrow;
    }
  }

  /// Display size of the video, known once its first frame is decoded.
  Future<(int, int)> _dimensions(NativePlayer native) async {
    final elapsed = Stopwatch()..start();
    while (!_disposed && elapsed.elapsed < const Duration(seconds: 15)) {
      final width = int.tryParse(await native.getProperty('video-params/dw'));
      final height = int.tryParse(await native.getProperty('video-params/dh'));
      if (width != null && height != null && width > 0 && height > 0)
        return (width, height);
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    throw StateError('No video');
  }

  Future<bool> _settled(NativePlayer native) async {
    final elapsed = Stopwatch()..start();
    while (!_disposed && elapsed.elapsed < const Duration(seconds: 10)) {
      // Give slow sources time, but do not hold up a newer position for long.
      if (_wanted != null && elapsed.elapsed > const Duration(seconds: 3)) break;
      await Future<void>.delayed(const Duration(milliseconds: 40));
      if (await native.getProperty('seeking') == 'no') return !_disposed;
    }
    return false;
  }

  /// Release the second player but keep the frames already loaded.
  void rest() {
    if (!_busy) _close();
  }

  void _close() {
    final player = _player;
    _player = null;
    if (player != null) unawaited(player.dispose().catchError((Object _) {}));
  }

  void dispose() {
    _disposed = true;
    _wanted = null;
    _frames.clear();
    _close();
  }
}

extension<T> on Stream<T> {
  Stream<T> startWithCurrent(T value) async* {
    yield value;
    yield* this;
  }
}
