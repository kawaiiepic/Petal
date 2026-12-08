import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/watch_party.dart';
import 'package:petal/models/episode.dart';

import 'support/recording_adapter.dart';

class PartyPlayer extends PlatformPlayer {
  PartyPlayer() : super(configuration: const PlayerConfiguration()) {
    state = const PlayerState(duration: Duration(minutes: 30));
  }
  int seeks = 0;
  @override
  Future<void> seek(Duration position) async {
    seeks++;
    state = state.copyWith(position: position);
  }

  @override
  Future<void> setRate(double rate) async {
    state = state.copyWith(rate: rate);
  }

  @override
  Future<void> play() async {
    state = state.copyWith(playing: true);
  }

  @override
  Future<void> pause() async {
    state = state.copyWith(playing: false);
  }
}

void main() {
  final adapter = RecordingAdapter();
  setUpAll(() {
    BackendApi.dio = Dio()..httpClientAdapter = adapter;
  });
  test('host shares playback changes and skips redundant updates', () async {
    final native = PartyPlayer();
    final player = Player(platformPlayer: native);
    final party = WatchParty(
      player: player,
      media: 7,
      episode: () => null,
      ready: () => true,
      onEnded: (_) {},
    );
    addTearDown(() async {
      party.dispose();
      await player.dispose();
    });
    final writes = <Map>[];
    adapter.respond = (request) {
      if (request.method == 'POST') {
        expect(request.data['media'], 7);
        expect(request.data['season'], isNull);
        expect(
          request.data.keys,
          unorderedEquals([
            'position',
            'rate',
            'playing',
            'media',
            'season',
            'episode',
          ]),
        );
        return jsonBody({'code': 'ABC123ABC123'}, status: 201);
      }
      if (request.method == 'PUT') writes.add(request.data as Map);
      return jsonBody({});
    };
    await party.create();
    expect(party.hosting, isTrue);
    await party.sync();
    await party.sync();
    expect(writes, hasLength(1));
    await native.play();
    await native.seek(const Duration(seconds: 90));
    await party.sync();
    expect(writes.last, {'position': 90000, 'rate': 1.0, 'playing': true});
    await native.pause();
    await party.sync();
    expect(writes.last['playing'], isFalse);
    party.leave();
    expect(party.code, isNull);
  });
  test(
    'guest follows host position, pause and speed and leaves an expired room',
    () async {
      final native = PartyPlayer();
      final player = Player(platformPlayer: native);
      final ended = <String>[];
      final party = WatchParty(
        player: player,
        media: 12,
        episode: () => Episode(seasonNumber: 1, episodeNumber: 2),
        ready: () => true,
        onEnded: ended.add,
      );
      addTearDown(() async {
        party.dispose();
        await player.dispose();
      });
      var position = 6500, playing = true;
      adapter.respond = (_) => jsonBody({
        'media': 12,
        'season': 1,
        'episode': 2,
        'position': position,
        'playing': playing,
        'rate': 1.5,
      });
      party.join('ABCD12345678');
      await party.sync();
      expect(player.state.position.inMilliseconds, 6500);
      expect(player.state.playing, isTrue);
      expect(player.state.rate, 1.5);
      position += 200;
      await party.sync();
      expect(native.seeks, 1);
      position = 1500;
      playing = false;
      await party.sync();
      expect(player.state.playing, isFalse);
      expect(player.state.position.inMilliseconds, 1500);
      adapter.respond = (_) => jsonBody({}, status: 404);
      await party.sync();
      expect(party.code, isNull);
      expect(ended, hasLength(1));
      expect(player.state.rate, 1.0);
    },
  );
}
