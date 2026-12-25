import 'dart:convert';

import 'package:dbus/dbus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/intro_database.dart';
import 'package:petal/api/library_status.dart';
import 'package:petal/api/system_media.dart';
import 'package:petal/api/update_check.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/pages/player/overlay/seek_slider.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart' show Center, ShadcnApp, SizedBox;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/recording_adapter.dart';

class _Player extends PlatformPlayer {
  _Player() : super(configuration: const PlayerConfiguration()) {
    state = state.copyWith(
      duration: const Duration(seconds: 100), position: const Duration(seconds: 20));
  }
  @override
  Future<void> playOrPause() async => state = state.copyWith(playing: !state.playing);
  @override
  Future<void> play() async => state = state.copyWith(playing: true);
  @override
  Future<void> pause() async => state = state.copyWith(playing: false);
  @override
  Future<void> seek(Duration position) async => state = state.copyWith(position: position);
}

void main() {
  final adapter = RecordingAdapter();
  setUpAll(() => BackendApi.dio = Dio()..httpClientAdapter = adapter);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    adapter.requests.clear();
  });

  test('media controls map to the player and reject stale seeks', () async {
    final player = Player(platformPlayer: _Player());
    final object = MprisObject(player);
    const interface = 'org.mpris.MediaPlayer2.Player';
    Future<DBusValue> read(String name) async =>
        (await object.getProperty(interface, name) as DBusMethodSuccessResponse)
            .returnValues.single.asVariant();
    Future<void> call(String name, [List<DBusValue> values = const []]) =>
        object.handleMethodCall(DBusMethodCall(
          sender: ':1', interface: interface, name: name, values: values));
    expect(await read('PlaybackStatus'), const DBusString('Paused'));
    await call('PlayPause');
    expect(await read('PlaybackStatus'), const DBusString('Playing'));
    await call('Seek', const [DBusInt64(500000000)]);
    expect(player.state.position, const Duration(seconds: 100));
    await call('SetPosition', [DBusObjectPath('/old/track'), const DBusInt64(0)]);
    expect(player.state.position, const Duration(seconds: 100));
    await call('Previous');
    expect(player.state.position, Duration.zero);
    var next = 0;
    expect(await read('CanGoNext'), const DBusBoolean(false));
    object.next = () => next++;
    expect(await read('CanGoNext'), const DBusBoolean(true));
    await call('Next');
    expect(next, 1);
    await player.dispose();
  });

  test('intro times ignore open-ended credits and implausible ranges', () {
    final ranges = IntroDatabase.parse({
      'intro': [
        {'start_ms': null, 'end_ms': 105072},
        {'start_ms': 5000, 'end_ms': 5500},
        {'start_ms': 0, 'end_ms': 9000000},
      ],
      'credits': [{'start_ms': 3250962, 'end_ms': null}],
      'recap': 'bad',
    });
    expect(ranges, [
      (start: Duration.zero, end: const Duration(milliseconds: 105072), label: 'intro'),
    ]);
    expect(IntroDatabase.parse('nope'), isEmpty);
  });

  test('updates compare versions and ask GitHub at most daily', () async {
    expect(UpdateCheck.isNewer('v0.10.0', '0.9.9'), isTrue);
    expect(UpdateCheck.isNewer('v0.4.0', '0.4.0'), isFalse);
    expect(UpdateCheck.isNewer('build-492', '0.4.0'), isFalse);
    PackageInfo.setMockInitialValues(appName: 'Petal', packageName: 'petal',
      version: '0.4.0', buildNumber: '1', buildSignature: '');
    adapter.respond = (_) => jsonBody({'tag_name': 'v0.5.0'});
    final now = DateTime(2026, 12, 25);
    final update = await UpdateCheck.check(now: now);
    expect((update!.version, update.current), ('0.5.0', '0.4.0'));
    await UpdateCheck.check(now: now.add(const Duration(hours: 2)));
    expect(adapter.requests.length, 1);
    adapter.respond = (_) => jsonBody({}, status: 500);
    expect((await UpdateCheck.check(now: now.add(const Duration(days: 2))))!.version, '0.5.0');
  });

  test('statuses stay local until supported, then unsent changes win', () async {
    SharedPreferences.setMockInitialValues({
      'library.status.user:p': jsonEncode({'show:1': 'hold', 'show:2': 'dropped'}),
    });
    BackendApi.authState.setLoggedIn({'id': 'user'});
    BackendApi.authState.setProfile(
      Profile(id: 'p', userId: 'user', name: 'p', createdAt: ''));
    addTearDown(() => BackendApi.authState.setLoggedIn(null));
    adapter.respond = (_) => jsonBody({'result': []});
    final key = BackendApi.profileCacheKey!;
    await LibraryStatuses.load(key);
    Iterable<RequestOptions> writes() => adapter.requests.where((r) => r.method == 'PUT');

    await LibraryStatuses.merge(key, [{'tmdb_id': 9, 'media_type': 'show'}]);
    expect(LibraryStatuses.synced.value, isFalse);
    expect(writes(), isEmpty);

    Map<String, dynamic> row(int id, String? status) =>
        {'tmdb_id': id, 'media_type': 'show', 'status': status};
    await LibraryStatuses.merge(key, [row(1, null), row(3, 'dropped')]);
    expect(LibraryStatuses.values.value, {
      'show:1': LibraryStatus.hold, 'show:2': LibraryStatus.dropped,
      'show:3': LibraryStatus.dropped,
    });
    expect(writes().map((r) => r.data['status']), ['hold', 'dropped']);

    adapter.respond = (_) => jsonBody({}, status: 503);
    await LibraryStatuses.set(key, 3, MediaType.show, null);
    adapter.requests.clear();
    adapter.respond = (_) => jsonBody({'result': []});
    // Another device cleared 1; the failed removal of 3 is sent again.
    await LibraryStatuses.merge(key, [row(1, null), row(2, 'dropped'), row(3, 'dropped')]);
    expect(LibraryStatuses.values.value, {'show:2': LibraryStatus.dropped});
    expect(writes().single.data, {'merge': false, 'status': null});
  });

  testWidgets('hovering the seek bar shows the time without seeking', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final player = Player(platformPlayer: _Player());
    await tester.pumpWidget(ShadcnApp(home: Center(child: SizedBox(width: 420,
      child: SeekSlider(player: player, visible: true)))));
    final bar = tester.getRect(find.byType(SeekSlider));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset(bar.left - 40, bar.center.dy));
    await mouse.moveTo(bar.center);
    await tester.pump();
    expect(find.textContaining('0:50'), findsOneWidget);
    expect(player.state.position, const Duration(seconds: 20));
    await mouse.moveTo(Offset(bar.left - 40, bar.center.dy));
    await tester.pump();
    expect(find.textContaining('0:50'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await player.dispose();
    debugDefaultTargetPlatformOverride = null;
  });
}
