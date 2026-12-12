import 'package:petal/api/backend/backend_api.dart';
import 'package:web_socket_channel/io.dart';
import 'dart:async';
import 'dart:convert';
import 'package:uuid/uuid.dart';

import 'package:petal/models/watch_session.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class WatchPresenceClient {
  final String baseUrl = "wss://petal-backend.blossomvale.dev/ws";
  final String? profileId;

  WebSocketChannel? _channel;
  bool _disposed = false;
  int _generation = 0;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  StreamSubscription? _sub;

  final _sessionsController = StreamController<List<WatchSession>>.broadcast();
  Stream<List<WatchSession>> get sessions => _sessionsController.stream;

  WatchPresenceClient({this.profileId});

  Future<int?> Function(String playbackId)? pauseForTransfer;
  final _requests = <String, Completer<int>>{};

  Future<int> takeOver(String playbackId) async {
    final channel = _channel;
    if (_disposed || channel == null) throw StateError('Device disconnected');
    final request = const Uuid().v4();
    final result = Completer<int>();
    _requests[request] = result;
    try {
      channel.sink.add(jsonEncode({'type': 'takeover', 'profileId': profileId,
        'request': request, 'playbackId': playbackId}));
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
      if (!_disposed && identical(channel, _channel)) {
        channel.sink.add(jsonEncode({'type': 'paused', 'profileId': profileId,
          'request': message['request'], 'playbackId': message['playbackId'], 'positionMs': position}));
      }
    }
  }

  void connect() { unawaited(_connect()); }

  Future<void> _connect() async {
    if (_disposed) return;
    _reconnectTimer?.cancel();
    final generation = ++_generation;
    try {
      final uri = Uri.parse(baseUrl).replace(
        queryParameters: profileId == null ? null : {'profileId': profileId!});
      final cookies = await BackendApi.cookieJar.loadForRequest(uri.replace(scheme: 'https'));
      if (_disposed || generation != _generation) return;
      if (!cookies.any((cookie) => cookie.name == 'auth')) { _scheduleReconnect(); return; }
      await _sub?.cancel();
      await _channel?.sink.close();
      if (_disposed || generation != _generation) return;
      final channel = IOWebSocketChannel.connect(uri, headers: {
        'Cookie': cookies.map((c) => '${c.name}=${c.value}').join('; '),
      });
      _channel = channel;
      _sub = channel.stream.listen((raw) {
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
              result?.completeError(StateError('Playback is no longer available'));
            }
          } else if (msg['type'] == 'sessions') {
            _sessionsController.add((msg['sessions'] as List)
                .map((s) => WatchSession.fromJson(Map<String, dynamic>.from(s as Map))).toList());
          }
        } catch (_) {}
      }, onError: (_) { if (generation == _generation) _scheduleReconnect(); },
         onDone: () { if (generation == _generation) _scheduleReconnect(); });
      await channel.ready;
    } catch (_) { if (!_disposed && generation == _generation) _scheduleReconnect(); }
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _sessionsController.add(const []);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), connect);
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
    if (_disposed || _channel == null) return;
    try { _channel?.sink.add(
      jsonEncode({
        'type': 'heartbeat',
        'profileId': profileId,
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
      }),
    ); } catch (_) {}
  }

  void sendStop() {
    if (_disposed) return;
    try { _channel?.sink.add(jsonEncode({'type': 'stop', 'profileId': profileId})); } catch (_) {}
  }

  void startHeartbeatLoop({
    required int tmdbId,
    required String mediaType,
    int? season,
    int? episode,
    required int Function() getPosition,
    required int Function() getDuration,
    Duration interval = const Duration(seconds: 10),
  }) {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(interval, (_) {
      sendHeartbeat(
        tmdbId: tmdbId,
        mediaType: mediaType,
        season: season,
        episode: episode,
        position: getPosition(),
        duration: getDuration(),
      );
    });
  }

  void stopHeartbeatLoop() {
    _heartbeatTimer?.cancel();
    sendStop();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _heartbeatTimer?.cancel();
    _reconnectTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    _sessionsController.close();
  }
}
