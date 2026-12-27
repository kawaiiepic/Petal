import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/decoder_recovery.dart';

void main() {
  late Map<String, String> mpv;
  late List<String> modes;
  late List<String> limits;
  late bool playing;
  late bool restartWorks;
  late DecoderRecovery recovery;

  setUp(() {
    mpv = {'path': 'a', 'hwdec': 'auto', 'hwdec-current': 'videotoolbox',
      'vd-lavc-software-fallback': '3'};
    modes = [];
    limits = [];
    playing = true;
    restartWorks = true;
    recovery = DecoderRecovery(
      get: (name) async => mpv[name] ?? '',
      set: (name, value) async {
        mpv[name] = value;
        if (name != 'hwdec') return;
        modes.add(value);
        limits.add(mpv['vd-lavc-software-fallback']!);
        mpv['hwdec-current'] = restartWorks ? 'videotoolbox' : 'no';
      },
      playing: () => playing,
    );
  });

  void send(List<AppLifecycleState> states) =>
      states.forEach(recovery.didChangeAppLifecycleState);

  Future<void> cover(WidgetTester tester, {bool suspend = false}) async {
    send([AppLifecycleState.inactive,
      if (suspend) ...[AppLifecycleState.hidden, AppLifecycleState.paused]]);
    await tester.pump();
  }

  void back() => send([AppLifecycleState.resumed]);

  Future<void> wait(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  testWidgets('a working decoder is left alone', (tester) async {
    await cover(tester);
    back();
    await wait(tester);
    expect(modes, isEmpty);
  });

  testWidgets('returning from the background restarts at once, even while paused', (tester) async {
    playing = false;
    await cover(tester, suspend: true);
    back();
    await tester.pump();
    expect(modes, ['auto,auto']);
    expect(limits, ['1000']);
    expect(mpv['vd-lavc-software-fallback'], '3');
    await wait(tester);
    expect(modes, hasLength(1));

    await cover(tester, suspend: true);
    back();
    await wait(tester);
    expect(modes, ['auto,auto', 'auto']);
  });

  testWidgets('a decoder lost after a paused video continues is restarted', (tester) async {
    playing = false;
    await cover(tester);
    back();
    await wait(tester);
    expect(modes, isEmpty);
    playing = true;
    recovery.onPlaying();
    mpv['hwdec-current'] = 'no';
    await wait(tester);
    expect(modes, hasLength(1));
  });

  testWidgets('leaving again after losing the decoder still recovers', (tester) async {
    await cover(tester);
    mpv['hwdec-current'] = 'no';
    back();
    await cover(tester);
    back();
    await wait(tester);
    expect(modes, hasLength(1));
  });

  testWidgets('failed restarts are retried a few times, then stop', (tester) async {
    restartWorks = false;
    await cover(tester, suspend: true);
    back();
    await wait(tester);
    expect(modes, hasLength(3));
  });

  testWidgets('files that never used hardware are not restarted', (tester) async {
    await cover(tester);
    back();
    await wait(tester);
    mpv.addAll({'path': 'b', 'hwdec-current': 'no'});
    await cover(tester, suspend: true);
    back();
    await wait(tester);
    expect(modes, isEmpty);
  });
}
