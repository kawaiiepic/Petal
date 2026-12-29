import 'package:petal/pages/player/overlay/seek_buffer_track.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassSlider;

import 'dart:async';
import 'dart:typed_data';

import 'package:petal/api/seek_preview.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:petal/pages/player/overlay/seek_preview_card.dart';
import 'package:petal/pages/player/overlay/seek_slider.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class FakeSeekPlayer extends PlatformPlayer {
  final targets = <Duration>[];
  Completer<void>? pending;
  bool fail = false;
  FakeSeekPlayer({Duration duration = const Duration(seconds: 100)})
    : super(configuration: const PlayerConfiguration()) {
    state = PlayerState(
      position: const Duration(seconds: 10),
      duration: duration,
    );
  }
  @override
  Future<void> seek(Duration target) async {
    targets.add(target);
    await pending?.future;
    if (fail) throw StateError('Seek rejected');
    position(target);
  }

  void position(Duration position) {
    state = state.copyWith(position: position);
    positionController.add(position);
  }

  void buffering(bool buffering) {
    state = state.copyWith(buffering: buffering);
    bufferingController.add(buffering);
  }

  void playing(bool playing) {
    state = state.copyWith(playing: playing);
    playingController.add(playing);
  }

  void duration(Duration duration) {
    state = state.copyWith(duration: duration);
    durationController.add(duration);
  }
}

Widget harness(Player player, {bool visible = true}) => ShadcnApp(
  home: Scaffold(
    child: SizedBox(
      width: 400,
      child: SeekSlider(player: player, visible: visible),
    ),
  ),
);

class FakePreview extends SeekPreview {
  FakePreview(super.url);
  final requests = <Duration>[];
  final frame = Uint8List(1);
  bool loaded = false;
  void Function()? arrived;
  @override
  void warm() {}
  @override
  Uint8List? near(Duration at) => loaded ? frame : null;
  @override
  void request(Duration at, void Function() onFrame) {
    requests.add(at);
    arrived = onFrame;
  }
}

void main() {
  testWidgets('dragging publishes a full-size frame until the seek settles', (tester) async {
    late FakePreview preview;
    SeekSlider.createPreview = (url) => preview = FakePreview(url);
    addTearDown(() => SeekSlider.createPreview = SeekPreview.new);
    final native = FakeSeekPlayer()..pending = Completer<void>();
    native.state = native.state.copyWith(playlist: Playlist([Media('file:///a.mkv')]));
    final player = Player(platformPlayer: native);
    final frame = ValueNotifier<Uint8List?>(null);
    await tester.pumpWidget(ShadcnApp(home: Scaffold(child: SizedBox(width: 400,
      child: SeekSlider(player: player, visible: true, scrubFrame: frame)))));
    GlassSlider slider() => tester.widget<GlassSlider>(find.byType(GlassSlider));
    slider().onChangeStart!(.2);
    slider().onChanged!(.5);
    await tester.pump();
    // Requests go out during the drag, and the main player is left alone.
    expect(preview.requests.last, const Duration(seconds: 50));
    expect(native.targets, isEmpty);
    expect(frame.value, isNull);
    preview.loaded = true;
    preview.arrived!();
    expect(frame.value, same(preview.frame));
    slider().onChangeEnd!(.5);
    await tester.pump(const Duration(seconds: 1));
    expect(frame.value, isNotNull);
    native.pending!.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(frame.value, isNull);
    expect(native.targets, [const Duration(seconds: 50)]);
    await tester.pumpWidget(const SizedBox.shrink());
    await player.dispose();
    frame.dispose();
  }, variant: const TargetPlatformVariant({
    TargetPlatform.linux, TargetPlatform.android, TargetPlatform.iOS,
  }));

  testWidgets('a finger drag shows the frame and time without a mouse', (tester) async {
    late FakePreview preview;
    SeekSlider.createPreview = (url) => preview = FakePreview(url)..loaded = true;
    addTearDown(() => SeekSlider.createPreview = SeekPreview.new);
    final native = FakeSeekPlayer();
    native.state = native.state.copyWith(playlist: Playlist([Media('file:///a.mkv')]));
    final player = Player(platformPlayer: native);
    final frame = ValueNotifier<Uint8List?>(null);
    await tester.pumpWidget(ShadcnApp(home: Scaffold(child: Center(child: SizedBox(
      width: 360,
      child: SeekSlider(player: player, visible: true, scrubFrame: frame))))));
    final rect = tester.getRect(find.byType(GlassSlider));
    final touch = await tester.startGesture(Offset(rect.left + 40, rect.center.dy));
    await touch.moveBy(const Offset(80, 0));
    await tester.pump();
    await touch.moveBy(const Offset(60, 0));
    await tester.pump();
    expect(preview.requests, isNotEmpty);
    expect(frame.value, same(preview.frame));
    expect(find.byType(SeekPreviewCard), findsOneWidget);
    await touch.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(frame.value, isNull);
    expect(find.byType(SeekPreviewCard), findsNothing);
    expect(native.targets, hasLength(1));
    await tester.pumpWidget(const SizedBox.shrink());
    await player.dispose();
    frame.dispose();
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS}));

  test('large frames shrink with a filter that mobile builds of mpv include', () {
    expect(SeekPreview.shrink(1920, 1080), 'format=convert=yes:w=640:h=360:dw=640:dh=360');
    expect(SeekPreview.shrink(3840, 1604), contains(':h=268:'));
    expect(SeekPreview.shrink(640, 360), isNull);
  });

  testWidgets(
    'releasing after a rendered drag sends the final position exactly once',
    (tester) async {
      final native = FakeSeekPlayer();
      final player = Player(platformPlayer: native);
      await tester.pumpWidget(harness(player));
      final rect = tester.getRect(find.byType(GlassSlider));
      final gesture = await tester.startGesture(
        Offset(rect.left + rect.width * .1, rect.center.dy),
      );
      await gesture.moveBy(Offset(rect.width * .3, 0));
      await tester.pump();
      await gesture.moveBy(Offset(rect.width * .2, 0));
      await tester.pump();
      final dragged = tester
          .widget<GlassSlider>(find.byType(GlassSlider))
          .value;
      expect(dragged, greaterThan(.1));
      expect(native.targets, isEmpty);
      await gesture.up();
      await tester.pump();
      expect(native.targets.length, 1);
      expect(
        native.targets.single.inMicroseconds,
        (dragged * native.state.duration.inMicroseconds).round(),
      );
      expect(
        tester.widget<GlassSlider>(find.byType(GlassSlider)).value,
        closeTo(dragged, .001),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await player.dispose();
    },
  );

  testWidgets(
    'rapid seeks keep the newest target and ignore older command completion',
    (tester) async {
      final native = FakeSeekPlayer()..pending = Completer<void>();
      final player = Player(platformPlayer: native);
      await tester.pumpWidget(harness(player));
      void seek(double value) {
        final slider = tester.widget<GlassSlider>(find.byType(GlassSlider));
        slider.onChangeStart!(value);
        slider.onChanged!(value);
        slider.onChangeEnd!(value);
      }

      seek(.3);
      await tester.pump();
      final first = native.pending!;
      native.pending = Completer<void>();
      seek(.7);
      await tester.pump();
      first.complete();
      await tester.pump();
      expect(
        tester.widget<GlassSlider>(find.byType(GlassSlider)).value,
        closeTo(.7, .001),
      );
      native.pending!.complete();
      await tester.pumpAndSettle();
      expect(native.targets, [
        const Duration(seconds: 30),
        const Duration(seconds: 70),
      ]);
      expect(
        tester.widget<GlassSlider>(find.byType(GlassSlider)).value,
        closeTo(.7, .001),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await player.dispose();
    },
  );

  testWidgets(
    'native position is not throttled and timeline freezes while buffering',
    (tester) async {
      final native = FakeSeekPlayer();
      final player = Player(platformPlayer: native);
      await tester.pumpWidget(harness(player));
      native.position(const Duration(seconds: 20));
      await tester.idle();
      await tester.pump();
      native.position(const Duration(seconds: 60));
      await tester.idle();
      await tester.pump();
      expect(tester.widget<GlassSlider>(find.byType(GlassSlider)).value, .6);
      native.playing(true);
      native.buffering(true);
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      expect(tester.widget<GlassSlider>(find.byType(GlassSlider)).value, .6);
      await tester.pumpWidget(const SizedBox.shrink());
      await player.dispose();
    },
  );

  testWidgets('resuming does not rebuild the timeline on every frame', (tester) async {
    final native = FakeSeekPlayer();
    final player = Player(platformPlayer: native);
    await tester.pumpWidget(harness(player));
    native.playing(true);
    await tester.pump();
    GlassSlider slider() => tester.widget<GlassSlider>(find.byType(GlassSlider));
    final resumed = slider();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(slider(), same(resumed));
    native.position(const Duration(seconds: 11));
    await tester.idle();
    await tester.pump();
    expect(slider().value, .11);
    await tester.pumpWidget(const SizedBox.shrink());
    await player.dispose();
  });

  testWidgets(
    'unknown duration is disabled and duration updates enable seeking safely',
    (tester) async {
      final native = FakeSeekPlayer(duration: Duration.zero);
      native.state = native.state.copyWith(buffer: const Duration(seconds: 10));
      final player = Player(platformPlayer: native);
      await tester.pumpWidget(harness(player));
      var slider = tester.widget<GlassSlider>(find.byType(GlassSlider));
      expect(slider.onChanged != null, isFalse);
      expect(
        tester.widget<SeekBufferTrack>(find.byType(SeekBufferTrack)).fraction,
        0,
      );
      native.duration(const Duration(seconds: 100));
      await tester.idle();
      await tester.pump();
      slider = tester.widget<GlassSlider>(find.byType(GlassSlider));
      expect(slider.onChanged != null, isTrue);
      expect(
        tester.widget<SeekBufferTrack>(find.byType(SeekBufferTrack)).fraction,
        .1,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await player.dispose();
    },
  );

  testWidgets(
    'seek failures restore actual position and disposal cancels pending UI work',
    (tester) async {
      final native = FakeSeekPlayer()..fail = true;
      final player = Player(platformPlayer: native);
      await tester.pumpWidget(harness(player));
      var slider = tester.widget<GlassSlider>(find.byType(GlassSlider));
      slider.onChangeStart!(.8);
      slider.onChangeEnd!(.8);
      await tester.pumpAndSettle();
      expect(find.text('Could not seek. Try again.'), findsOneWidget);
      expect(tester.widget<GlassSlider>(find.byType(GlassSlider)).value, .1);
      native.fail = false;
      native.pending = Completer<void>();
      slider = tester.widget<GlassSlider>(find.byType(GlassSlider));
      slider.onChangeStart!(.4);
      slider.onChangeEnd!(.4);
      await tester.pumpWidget(const SizedBox.shrink());
      native.pending!.complete();
      await tester.pump();
      expect(tester.takeException(), isNull);
      await player.dispose();
    },
  );

  testWidgets(
    'cancelled drags do not seek and swapping players detaches old events',
    (tester) async {
      final a = FakeSeekPlayer();
      final b = FakeSeekPlayer();
      final first = Player(platformPlayer: a);
      final second = Player(platformPlayer: b);
      await tester.pumpWidget(harness(first));
      final rect = tester.getRect(find.byType(GlassSlider));
      final gesture = await tester.startGesture(
        Offset(rect.left + rect.width * .1, rect.center.dy),
      );
      await gesture.moveBy(const Offset(100, 0));
      await tester.pump();
      await gesture.cancel();
      await tester.pump();
      expect(a.targets, isEmpty);
      await tester.pumpWidget(harness(second));
      a.position(const Duration(seconds: 80));
      await tester.pump();
      expect(tester.widget<GlassSlider>(find.byType(GlassSlider)).value, .1);
      await tester.pumpWidget(const SizedBox.shrink());
      await first.dispose();
      await second.dispose();
    },
  );
}
