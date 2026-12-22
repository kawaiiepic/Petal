import 'package:flutter_test/flutter_test.dart';
import 'package:petal/pages/player/playback_error_guard.dart';

void main() {
  test('an unavailable audio device is distinct from a video failure', () {
    expect(PlaybackErrorGuard.isAudioOutputWarning(
      'Could not open/initialize audio device -> no sound.'), isTrue);
    expect(PlaybackErrorGuard.isAudioOutputWarning('Could not open stream'), isFalse);
  });

  testWidgets('only persistent playback failures interrupt the player', (
    tester,
  ) async {
    final guard = PlaybackErrorGuard();
    var position = Duration.zero;
    var completed = false;
    var interruptions = 0;
    void error() => guard.check(
      position: () => position,
      completed: () => completed,
      onStalled: () => interruptions++,
    );
    error();
    await tester.pump(const Duration(milliseconds: 500));
    position = const Duration(milliseconds: 250);
    await tester.pump(const Duration(seconds: 1));
    expect(interruptions, 0);
    error();
    await tester.pump(const Duration(seconds: 1));
    error();
    await tester.pump(const Duration(milliseconds: 500));
    expect(interruptions, 1);
    error();
    completed = true;
    await tester.pump(const Duration(seconds: 2));
    expect(interruptions, 1);
    completed = false;
    error();
    guard.cancel();
    await tester.pump(const Duration(seconds: 2));
    expect(interruptions, 1);
  });
}
