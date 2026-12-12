import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/backend/watch_presence_client.dart';

void main() {
  test('publishes before handshake, replays latest playback on reconnect, and stops', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final accepted = StreamController<WebSocket>();
    final sockets = StreamIterator(accepted.stream);
    final upgrades = server.listen((request) async {
      expect(request.uri.queryParameters['profileId'], 'profile');
      expect(request.headers.value('cookie'), 'auth=test');
      accepted.add(await WebSocketTransformer.upgrade(request));
    });
    final client = WatchPresenceClient(
      profileId: 'profile',
      endpoint: Uri.parse('ws://127.0.0.1:${server.port}/ws'),
      authHeader: (_) async => 'auth=test',
      reconnectDelay: const Duration(milliseconds: 10),
    );
    void publish(int position) => client.sendHeartbeat(
      tmdbId: 17,
      mediaType: 'movie',
      title: 'A film',
      position: position,
      duration: 100,
      playbackId: 'current',
    );
    final events = <StreamIterator<dynamic>>[];
    Future<(WebSocket, StreamIterator<dynamic>)> nextSocket() async {
      expect(
        await sockets.moveNext().timeout(const Duration(seconds: 3)),
        isTrue,
      );
      final socket = sockets.current;
      final event = StreamIterator(socket);
      events.add(event);
      return (socket, event);
    }

    Future<Map<String, dynamic>> nextMessage(
      StreamIterator<dynamic> event,
    ) async {
      expect(
        await event.moveNext().timeout(const Duration(seconds: 3)),
        isTrue,
      );
      return jsonDecode(event.current as String) as Map<String, dynamic>;
    }

    try {
      publish(23);
      client.connect();
      final (first, firstMessages) = await nextSocket();
      expect(
        await nextMessage(firstMessages),
        containsPair('checkpoint', true),
      );
      publish(38); // This update is queued behind the server's rate limit.
      unawaited(first.close(WebSocketStatus.goingAway));
      final (second, secondMessages) = await nextSocket();
      final replay = await nextMessage(secondMessages);
      expect(replay['position'], 38);
      expect(replay['playbackId'], 'current');
      client.sendStop();
      expect(await nextMessage(secondMessages), containsPair('type', 'stop'));
      unawaited(second.close(WebSocketStatus.goingAway));
      final (_, thirdMessages) = await nextSocket();
      publish(55);
      final resumed = await nextMessage(thirdMessages);
      expect(
        resumed['position'],
        55,
        reason: 'stopped playback must not be replayed',
      );
    } finally {
      client.dispose();
      for (final event in events) {
        await event.cancel();
      }
      await sockets.cancel();
      await upgrades.cancel();
      await server.close(force: true);
      await accepted.close();
    }
  });
}
