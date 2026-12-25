import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

/// Small frames for the seek bar, taken by a second muted player that only
/// exists after the pointer rests on the bar. Any failure turns previews off for
/// this source; it must never affect the main player.
class SeekPreview {
  SeekPreview(this.url);
  final String url;
  static const step = Duration(seconds: 10);
  static const _keep = 80;

  /// Pointer hover and spare decoding power make this a desktop feature.
  static bool get supported => !kIsWeb && const {
    TargetPlatform.linux, TargetPlatform.windows, TargetPlatform.macOS,
  }.contains(defaultTargetPlatform);

  final _frames = LinkedHashMap<int, Uint8List>();
  Player? _player;
  int? _wanted;
  bool _busy = false, _failed = false, _disposed = false;
  int _misses = 0;

  static int bucket(Duration at) => at.inSeconds ~/ step.inSeconds;
  Uint8List? operator [](Duration at) => _frames[bucket(at)];

  /// Loads the frame near [at]. Only the newest request is kept while busy.
  /// [onFrame] runs whenever a frame arrives.
  void request(Duration at, void Function() onFrame) {
    final wanted = bucket(at);
    if (_failed || _disposed || _frames.containsKey(wanted)) return;
    _wanted = wanted;
    if (!_busy) unawaited(_run(onFrame));
  }

  Future<void> _run(void Function() onFrame) async {
    _busy = true;
    try {
      final player = _player ??= await _open();
      final native = player.platform as NativePlayer;
      while (!_disposed && _wanted != null) {
        final target = _wanted!;
        _wanted = null;
        await player.seek(step * target);
        final frame = await _settled(native) ? await player.screenshot() : null;
        if (_disposed) return;
        if (frame == null || frame.isEmpty) {
          if (++_misses >= 3) throw StateError('No preview frames');
          continue;
        }
        _misses = 0;
        _frames[target] = frame;
        if (_frames.length > _keep) _frames.remove(_frames.keys.first);
        onFrame();
      }
    } catch (_) {
      _failed = true;
      _close();
    } finally {
      _busy = false;
    }
  }

  Future<Player> _open() async {
    final player = Player(
      configuration: const PlayerConfiguration(
        muted: true, bufferSize: 4 * 1024 * 1024, vo: 'null',
      ),
    );
    try {
      final native = player.platform as NativePlayer;
      for (final (name, value) in const [
        ('vid', 'auto'), ('aid', 'no'), ('sid', 'no'), ('hwdec', 'no'),
        ('hr-seek', 'no'), ('cache-on-disk', 'no'),
        ('vd-lavc-threads', '2'), ('vd-lavc-skiploopfilter', 'all'),
        ('cache-secs', '2'), ('demuxer-readahead-secs', '1'),
        ('vf', 'scale=320:-2'),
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
      if (_disposed) throw StateError('Closed');
      return player;
    } catch (_) {
      unawaited(player.dispose());
      rethrow;
    }
  }

  Future<bool> _settled(NativePlayer native) async {
    for (var i = 0; i < 120 && !_disposed; i++) {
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
