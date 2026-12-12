import 'dart:async';
import 'dart:convert';

import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/watch_session.dart';
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class WatchPresenceClient {
  final String? profileId;
  final Uri _endpoint;
  final Future<String?> Function(Uri) _authHeader;
  final Duration _reconnectDelay;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _reconnectTimer, _sendTimer;
  bool _disposed = false, _ready = false;
  int _generation = 0;
  final _clock = Stopwatch()..start();
  int? _lastSentMs;
  String? _latestHeartbeat;

  final _sessionsController = StreamController<List<WatchSession>>.broadcast();
  Stream<List<WatchSession>> get sessions => _sessionsController.stream;

  WatchPresenceClient({
    this.profileId,
    Uri? endpoint,
    Future<String?> Function(Uri)? authHeader,
    Duration reconnectDelay = const Duration(seconds: 3),
  }) : _endpoint = endpoint ?? _defaultEndpoint(),
       _authHeader = authHeader ?? _cookieHeader,
       _reconnectDelay = reconnectDelay;

  static Uri _defaultEndpoint() {
    final base = Uri.parse(Api.ServerUrl);
    return base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '/ws',
    );
  }

  static Future<String?> _cookieHeader(Uri address) async {
    final cookies = await BackendApi.cookieJar.loadForRequest(
      address.replace(scheme: address.scheme == 'wss' ? 'https' : 'http'),
    );
    if (!cookies.any((cookie) => cookie.name == 'auth')) return null;
    return cookies.map((c) => '${c.name}=${c.value}').join('; ');
  }

  Future<int?> Function(String playbackId)? pauseForTransfer;
  final _requests = <String, Completer<int>>{};

  Future<int> takeOver(String playbackId) async {
    final channel = _channel;
    if (_disposed || !_ready || channel == null)
      throw StateError('Device disconnected');
    final request = const Uuid().v4();
    final result = Completer<int>();
    _requests[request] = result;
    try {
      channel.sink.add(
        jsonEncode({
          'type': 'takeover',
          'profileId': profileId,
          'request': request,
          'playbackId': playbackId,
        }),
      );
      return await result.future.timeout(const Duration(seconds: 12));
    } finally {
      _requests.remove(request);
    }
  }

  Future<void> _pause(WebSocketChannel channel, Map message) async {
    int? position;
    try {
      position = await pauseForTransfer?.call(message['playbackId'] as String);
    } finally {
      if (position != null) _forgetPlayback();
      if (!_disposed && _ready && identical(channel, _channel)) {
        channel.sink.add(
          jsonEncode({
            'type': 'paused',
            'profileId': profileId,
            'request': message['request'],
            'playbackId': message['playbackId'],
            'positionMs': position,
          }),
        );
      }
    }
  }

  void connect() => unawaited(_connect());

  Future<void> _connect() async {
    if (_disposed) return;
    _reconnectTimer?.cancel();
    _ready = false;
    final generation = ++_generation;
    try {
      final uri = _endpoint.replace(
        queryParameters: profileId == null ? null : {'profileId': profileId!},
      );
      final cookies = await _authHeader(uri);
      if (_disposed || generation != _generation) return;
      if (cookies == null) {
        _scheduleReconnect();
        return;
      }
      await _sub?.cancel();
      await _channel?.sink.close();
      if (_disposed || generation != _generation) return;
      final channel = IOWebSocketChannel.connect(
        uri,
        headers: {'Cookie': cookies},
        pingInterval: const Duration(seconds: 10),
        connectTimeout: const Duration(seconds: 10),
      );
      _channel = channel;
      _sub = channel.stream.listen(
        (raw) {
          if (_disposed || generation != _generation) return;
          try {
            final msg = jsonDecode(raw as String);
            if (msg['type'] == 'pauseForTransfer') {
              unawaited(_pause(channel, msg as Map).catchError((Object _) {}));
            } else if (msg['type'] == 'transferResult') {
              final result = _requests.remove(msg['request']);
              final position = msg['positionMs'];
              if (position is int && position >= 0) {
                result?.complete(position);
              } else {
                result?.completeError(
                  StateError('Playback is no longer available'),
                );
              }
            } else if (msg['type'] == 'sessions') {
              _sessionsController.add(
                (msg['sessions'] as List)
                    .map(
                      (s) => WatchSession.fromJson(
                        Map<String, dynamic>.from(s as Map),
                      ),
                    )
                    .toList(),
              );
            }
          } catch (_) {}
        },
        onError: (_) {
          if (generation == _generation) _scheduleReconnect();
        },
        onDone: () {
          if (generation == _generation) _scheduleReconnect();
        },
      );
      await channel.ready;
      if (_disposed ||
          generation != _generation ||
          _reconnectTimer?.isActive == true)
        return;
      _ready = true;
      _lastSentMs = null;
      _flushHeartbeat();
    } catch (_) {
      if (!_disposed && generation == _generation) _scheduleReconnect();
    }
  }

  void _failTransfers() {
    for (final result in _requests.values) {
      result.completeError(StateError('Device disconnected'));
    }
    _requests.clear();
  }

  void _scheduleReconnect() {
    if (_disposed || _reconnectTimer?.isActive == true) return;
    _ready = false;
    _sendTimer?.cancel();
    _failTransfers();
    _sessionsController.add(const []);
    _reconnectTimer = Timer(_reconnectDelay, connect);
  }

  void sendHeartbeat({
    required int tmdbId,
    required String mediaType,
    int? season,
    int? episode,
    required int position,
    required int duration,
    String? title,
    String? episodeTitle,
    bool playing = true,
    String? playbackId,
    String? device,
  }) {
    if (_disposed) return;
    _latestHeartbeat = jsonEncode({
      'type': 'heartbeat',
      'profileId': profileId,
      'checkpoint': true,
      'tmdbId': tmdbId,
      'mediaType': mediaType,
      'title': title ?? 'Media $tmdbId',
      'episodeTitle': episodeTitle,
      'season': season,
      'episode': episode,
      'position': position,
      'duration': duration,
      'playing': playing,
      'playbackId': playbackId,
      'device': device,
    });
    _flushHeartbeat();
  }

  void _flushHeartbeat() {
    _sendTimer?.cancel();
    final payload = _latestHeartbeat;
    if (!_ready || payload == null) return;
    final last = _lastSentMs;
    final remaining = last == null
        ? 0
        : 1100 - (_clock.elapsedMilliseconds - last);
    if (remaining > 0) {
      _sendTimer = Timer(Duration(milliseconds: remaining), _flushHeartbeat);
      return;
    }
    try {
      _channel?.sink.add(payload);
      _lastSentMs = _clock.elapsedMilliseconds;
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _forgetPlayback() {
    _latestHeartbeat = null;
    _sendTimer?.cancel();
  }

  void sendStop() {
    _forgetPlayback();
    if (_disposed || !_ready) return;
    try {
      _channel?.sink.add(jsonEncode({'type': 'stop', 'profileId': profileId}));
    } catch (_) {}
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _forgetPlayback();
    _failTransfers();
    _reconnectTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    _sessionsController.close();
  }
}
