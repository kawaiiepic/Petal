import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/decoder_recovery.dart';

void main() {
  late Map<String, String> mpv;
  late List<String> writes;
  late bool playing;
  late DecoderRecovery recovery;

  setUp(() {
    mpv = {'hwdec': 'auto', 'hwdec-current': 'videotoolbox',
      'frame-drop-count': '0', 'decoder-frame-drop-count': '0', 'avsync': '0'};
    writes = [];
    playing = true;
    recovery = DecoderRecovery(
      get: (name) async => mpv[name] ?? '',
      set: (name, value) async => writes.add('$name=$value'),
      playing: () => playing,
    );
  });

  Future<void> leave(WidgetTester tester) async {
    recovery.didChangeAppLifecycleState(AppLifecycleState.inactive);
    await tester.pump();
  }

  void back() => recovery.didChangeAppLifecycleState(AppLifecycleState.resumed);

  Future<void> wait(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  testWidgets('healthy playback is left alone', (tester) async {
    await leave(tester);
    back();
    await wait(tester);
    expect(writes, isEmpty);
  });

  testWidgets('a lost hardware decoder is restarted once', (tester) async {
    await leave(tester);
    mpv['hwdec-current'] = 'no';
    back();
    await wait(tester);
    expect(writes, ['hwdec=no', 'hwdec=auto']);
  });

  testWidgets('video that never used hardware is not restarted', (tester) async {
    mpv['hwdec-current'] = 'no';
    await leave(tester);
    back();
    await wait(tester);
    expect(writes, isEmpty);
  });

  testWidgets('a brief drop is ignored but continued dropping recovers', (tester) async {
    await leave(tester);
    back();
    await tester.pump();
    mpv['frame-drop-count'] = '30';
    await wait(tester);
    expect(writes, isEmpty);

    await leave(tester);
    back();
    await tester.pump();
    mpv['frame-drop-count'] = '60';
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    mpv['frame-drop-count'] = '90';
    await wait(tester);
    expect(writes, ['hwdec=no', 'hwdec=auto']);
  });

  testWidgets('a decoder lost just after returning is also caught', (tester) async {
    await leave(tester);
    back();
    await tester.pump(const Duration(milliseconds: 500));
    mpv['hwdec-current'] = 'no';
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(writes, ['hwdec=no', 'hwdec=auto']);
    await wait(tester);
  });

  testWidgets('the check waits for playback to continue', (tester) async {
    await leave(tester);
    mpv['hwdec-current'] = 'no';
    playing = false;
    back();
    await wait(tester);
    expect(writes, isEmpty);
    playing = true;
    recovery.onPlaying();
    await wait(tester);
    expect(writes, ['hwdec=no', 'hwdec=auto']);
  });
}
