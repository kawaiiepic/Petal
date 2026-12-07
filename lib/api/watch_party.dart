import 'dart:async';

import 'package:dio/dio.dart';
import 'package:media_kit/media_kit.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/episode.dart';

class WatchParty {
  WatchParty({
    required this.player,
    required this.media,
    required this.episode,
    required this.ready,
    required this.onEnded,
  });

  final Player player;
  final int media;
  final Episode? Function() episode;
  final bool Function() ready;
  final void Function(String message) onEnded;
  final _profile = BackendApi.profileCacheKey;
  static String get _url => '${Api.ServerUrl}/watch-parties';
  String? code;
  bool hosting = false;
  bool _busy = false;
  bool _disposed = false;
  Timer? _timer;
  int _generation = 0;
  double? _originalRate;
  DateTime? _lastSuccess;
  ({int position, double rate, bool playing})? _published;
  final _sincePublish = Stopwatch();

  static Future<Map<String, dynamic>> read(String code) async =>
      (await BackendApi.dio.get<Map<String, dynamic>>('$_url/$code')).data!;

  static Future<Uri> destination(String code) async {
    final data = await read(code);
    return Uri(
      path: '/player',
      queryParameters: {
        'party': code,
        'media': '${data['media']}',
        if (data['season'] != null) 's': '${data['season']}',
        if (data['episode'] != null) 'e': '${data['episode']}',
      },
    );
  }

  ({int position, double rate, bool playing}) get _playback => (
    position: player.state.position.inMilliseconds.clamp(0, 604800000),
    playing:
        player.state.playing &&
        !player.state.buffering &&
        !player.state.completed &&
        ready(),
    rate: player.state.rate,
  );

  Future<void> _publish(String room) async {
    final next = _playback, last = _published;
    final elapsed = _sincePublish.elapsedMilliseconds;
    if (last != null &&
        elapsed < 15000 &&
        next.playing == last.playing &&
        next.rate == last.rate) {
      final expected = last.position + (last.playing ? elapsed * last.rate : 0);
      if ((next.position - expected).abs() < 650) return;
    }
    _sincePublish
      ..reset()
      ..start();
    _published = null;
    await BackendApi.dio.put(
      '$_url/$room',
      data: {
        'position': next.position,
        'rate': next.rate,
        'playing': next.playing,
      },
    );
    _published = next;
  }

  Future<void> create() async {
    if (_busy || code != null || _disposed || !ready()) return;
    final generation = _generation;
    _busy = true;
    try {
      final playback = _playback;
      final result = await BackendApi.dio.post<Map<String, dynamic>>(
        _url,
        data: {
          'position': playback.position,
          'rate': playback.rate,
          'playing': playback.playing,
          'media': media,
          if (BackendApi.authState.selectedProfile?.id case final profile?)
            'profile': profile,
          'season': episode()?.seasonNumber,
          'episode': episode()?.episodeNumber,
        },
      );
      final created = result.data!['code'] as String;
      if (_disposed ||
          generation != _generation ||
          BackendApi.profileCacheKey != _profile) {
        unawaited(_close(created));
        return;
      }
      hosting = true;
      _start(created);
    } finally {
      _busy = false;
    }
  }

  void join(String invitation) {
    _start(invitation);
  }

  void _start(String invitation) {
    code = invitation;
    _lastSuccess = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => sync());
  }

  Future<void> sync() async {
    final room = code;
    final generation = _generation;
    bool current() =>
        !_disposed &&
        generation == _generation &&
        _profile == BackendApi.profileCacheKey;
    if (room == null || _disposed || _busy) return;
    if (_profile != BackendApi.profileCacheKey) {
      leave();
      onEnded('You left the watch party when your profile changed.');
      return;
    }
    if (!hosting && !ready()) return;
    _busy = true;
    try {
      if (hosting) {
        await _publish(room);
      } else {
        final snapshot = await read(room);
        if (!current() || !ready()) return;
        if (snapshot['media'] != media ||
            snapshot['season'] != episode()?.seasonNumber ||
            snapshot['episode'] != episode()?.episodeNumber) {
          leave();
          onEnded('This party is for a different title.');
          return;
        }
        _originalRate ??= player.state.rate;
        final target = Duration(
          milliseconds: (snapshot['position'] as int).clamp(
            0,
            player.state.duration.inMilliseconds,
          ),
        );
        final rate = (snapshot['rate'] as num).toDouble();
        if (player.state.rate != rate) await player.setRate(rate);
        if (!current() || !ready()) return;
        final playing = snapshot['playing'] == true;
        if ((player.state.position - target).abs() >
            Duration(milliseconds: playing ? 1500 : 350)) {
          await player.seek(target);
        }
        if (!current() || !ready()) return;
        if (playing != player.state.playing) {
          if (playing) {
            await player.play();
          } else {
            await player.pause();
          }
        }
      }
      _lastSuccess = DateTime.now();
    } catch (error) {
      if (!current()) return;
      final expired =
          error is DioException &&
          [401, 403, 404].contains(error.response?.statusCode);
      if (expired ||
          DateTime.now().difference(_lastSuccess!) >
              const Duration(seconds: 30)) {
        leave();
        onEnded(
          expired
              ? 'The watch party has ended.'
              : 'Lost connection to the watch party.',
        );
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _close(String room) async {
    try {
      await BackendApi.dio.delete('$_url/$room');
    } catch (_) {
      // The room expires when host updates stop.
    }
  }

  void leave() {
    _generation++;
    _timer?.cancel();
    final room = code;
    code = null;
    if (hosting && room != null) unawaited(_close(room));
    hosting = false;
    _published = null;
    _sincePublish.stop();
    final rate = _originalRate;
    _originalRate = null;
    if (rate != null && ready() && player.state.rate != rate) {
      unawaited(player.setRate(rate).catchError((Object _) {}));
    }
  }

  void dispose() {
    leave();
    _disposed = true;
  }
}
