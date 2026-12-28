import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:petal/app/petal_app.dart';
import 'package:petal/pages/player/overlay/player_controls.dart';
import 'package:petal/pages/player/overlay/control_button.dart';
import 'package:petal/pages/player/overlay/volume_button.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

class FeaturePlayer extends PlatformPlayer {
  final seeks = <Duration>[];
  FeaturePlayer() : super(configuration: const PlayerConfiguration()) {
    state = PlayerState(
      position: const Duration(seconds: 20),
      duration: const Duration(seconds: 100),
      playlist: Playlist([
        Media(
          'file:///video.mp4',
          extras: {'offline': true, 'title': 'Local video'},
        ),
      ]),
    );
  }
  @override
  Future<void> playOrPause() async {
    state = state.copyWith(playing: !state.playing);
    playingController.add(state.playing);
  }

  @override
  Future<void> setVolume(double volume) async {
    state = state.copyWith(volume: volume);
    volumeController.add(volume);
  }

  @override
  Future<void> setRate(double rate) async {
    state = state.copyWith(rate: rate);
    rateController.add(rate);
  }

  @override
  Future<void> setSubtitleTrack(SubtitleTrack track) async {
    state = state.copyWith(track: Track(subtitle: track));
  }

  void offer(List<SubtitleTrack> subtitles) {
    state = state.copyWith(
      tracks: Tracks(subtitle: subtitles),
      track: Track(subtitle: SubtitleTrack.no()),
    );
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    state = state.copyWith(position: position);
    positionController.add(position);
  }
}

class FeatureController extends Fake implements VideoController {
  @override
  final Player player;
  FeatureController(this.player);
}

class FeatureVideoState extends Fake implements VideoState {
  EdgeInsets? subtitlePadding;
  @override
  void setSubtitleViewPadding(
    EdgeInsets padding, {
    Duration duration = const Duration(milliseconds: 100),
  }) => subtitlePadding = padding;

  @override
  final Video widget;
  bool fullscreen = false;
  int toggles = 0;
  FeatureVideoState(Player player)
    : widget = Video(controller: FeatureController(player));
  @override
  bool isFullscreen() => fullscreen;
  @override
  Future<void> toggleFullscreen() async {
    fullscreen = !fullscreen;
    toggles++;
  }

  @override
  String toString({DiagnosticLevel minLevel = DiagnosticLevel.info}) =>
      'FeatureVideoState';
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  testWidgets(
    'desktop shortcuts control playback, seek, volume, mute, speed and fullscreen',
    (tester) async {
      final native = FeaturePlayer();
      final player = Player(platformPlayer: native);
      final video = FeatureVideoState(player);
      await tester.pumpWidget(
        Sizer(
          builder: (_, _, _) => ShadcnApp(
            navigatorKey: PetalApp.rootNavigatorKey,
            home: Scaffold(
              child: SizedBox(
                width: 800,
                height: 500,
                child: PlayerControls(state: video, audioUnavailable: true),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final filled = find.byWidgetPredicate(
        (w) => w is ControlButton && w.filled,
      );
      expect(filled, findsWidgets);
      for (final element in filled.evaluate()) {
        final button = element.widget as ControlButton;
        expect(
          tester.getSize(find.byWidget(button)),
          Size.square(button.diameter),
        );
        expect(
          find.descendant(
            of: find.byWidget(button),
            matching: find.byType(glass.GlassButton),
          ),
          findsOneWidget,
        );
      }
      final volume = find.byType(VolumeButton);
      final height = tester.getSize(volume).height;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(volume));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.descendant(of: volume, matching: find.byType(glass.GlassSlider)), findsOneWidget);
      expect(tester.getSize(volume).height, height);
      await mouse.removePointer();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        tester.getTopLeft(find.textContaining('Sound unavailable')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.text('Local video')).dy),
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(player.state.playing, isTrue);
      double visibility() => tester
          .widget<AnimatedOpacity>(find.byType(AnimatedOpacity).first)
          .opacity;
      await tester.pump(const Duration(seconds: 4));
      expect(visibility(), 0);
      expect(video.subtitlePadding?.bottom, 24);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.pump();
      expect(player.state.playing, isFalse);
      await tester.pump(const Duration(seconds: 4));
      expect(visibility(), 1);
      expect(video.subtitlePadding?.bottom, 136);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(native.seeks.last, const Duration(seconds: 30));
      expect(find.text('+10'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
      await tester.pump();
      expect(native.seeks.last, const Duration(seconds: 20));
      expect(find.text('+10'), findsNothing);
      expect(find.text('−10'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('−10'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(player.state.volume, 95);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pump();
      expect(player.state.volume, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pump();
      expect(player.state.volume, 95);
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await tester.pump();
      expect(player.state.rate, 1.25);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pump();
      expect(player.state.track.subtitle.id, 'no');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.pump();
      expect(video.fullscreen, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(video.fullscreen, isFalse);
      expect(video.toggles, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonA);
      await tester.pump();
      expect(player.state.playing, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonRight1);
      expect(native.seeks.last, const Duration(seconds: 30));
      await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonLeft1);
      expect(native.seeks.last, const Duration(seconds: 20));
      final before = native.seeks.length;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(native.seeks.length, before);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await player.dispose();
    },
  );

  testWidgets('skipping back shows subtitles briefly unless they are chosen', (
    tester,
  ) async {
    final native = FeaturePlayer()
      ..offer(const [
        SubtitleTrack('no', null, null),
        SubtitleTrack('1', 'French', 'fre'),
        SubtitleTrack('2', 'English', 'eng'),
      ]);
    final player = Player(platformPlayer: native);
    String subtitle() => player.state.track.subtitle.id;
    await tester.pumpWidget(
      Sizer(
        builder: (_, _, _) => ShadcnApp(
          navigatorKey: PetalApp.rootNavigatorKey,
          home: Scaffold(
            child: PlayerControls(state: FeatureVideoState(player)),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(subtitle(), 'no');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(subtitle(), '2');
    await tester.pump(const Duration(seconds: 6));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(seconds: 6));
    expect(subtitle(), '2');
    await tester.pump(const Duration(seconds: 5));
    expect(subtitle(), 'no');

    // Turning subtitles off by hand ends the temporary ones for good.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(subtitle(), '2');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    final chosen = subtitle();
    await tester.pump(const Duration(seconds: 12));
    expect(subtitle(), chosen);
    await tester.pumpWidget(const SizedBox.shrink());
    await player.dispose();
  });
}
