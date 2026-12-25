// Linux profile harness: pass a local video and a portrait JPEG to the bundle.
import 'dart:async';
import 'dart:io';
import 'dart:ui' show FrameTiming;

import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:petal/api/retained_player.dart';
import 'package:petal/api/cache/artwork_cache.dart';
import 'package:petal/app/petal_app.dart';
import 'package:petal/pages/player/overlay/player_controls.dart';
import 'package:petal/pages/player/player_theme.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:petal/widgets/media/media_shelf.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

final _frames = <FrameTiming>[];
final _gpu = <int>[];
final _busy = File(
  Platform.environment['PETAL_GPU_BUSY_PATH'] ??
      '/sys/class/drm/card1/device/gpu_busy_percent',
);
int _rss = 0;
int _cache = 0;

void _sample() {
  final rss = ProcessInfo.currentRss;
  final bytes = PaintingBinding.instance.imageCache.currentSizeBytes;
  if (rss > _rss) _rss = rss;
  if (bytes > _cache) _cache = bytes;
  try {
    if (!_busy.existsSync()) return;
    final value = int.tryParse(_busy.readAsStringSync().trim());
    if (value != null) _gpu.add(value);
  } on FileSystemException {
    // GPU telemetry is optional on systems without readable DRM counters.
  }
}

void _report(String phase) {
  _sample();
  String times(Duration Function(FrameTiming) select) {
    final us = _frames.map((f) => select(f).inMicroseconds).toList()..sort();
    if (us.isEmpty) return 'n/a';
    return '${us[us.length ~/ 2]}/${us[((us.length - 1) * .95).round()]}';
  }

  final slow = _frames
      .where(
        (f) =>
            f.buildDuration.inMicroseconds > 16667 ||
            f.rasterDuration.inMicroseconds > 16667,
      )
      .length;
  final gpu = _gpu.isEmpty
      ? 'n/a'
      : '${_gpu.reduce((a, b) => a + b) ~/ _gpu.length}%';
  print(
    'PROFILE $phase frames=${_frames.length} p50/p95_us build=${times((f) => f.buildDuration)} '
    'raster=${times((f) => f.rasterDuration)} over16ms=$slow peakRSS=${_rss >> 20}MiB '
    'imageCache=${_cache >> 20}MiB systemGPU=$gpu',
  );
  _frames.clear();
  _gpu.clear();
  _rss = _cache = 0;
}

Future<void> main(List<String> args) async {
  if (args.length != 2)
    throw ArgumentError('Expected video path and JPEG path');
  final startup = Stopwatch()..start();
  final cycles = int.parse(Platform.environment['PETAL_PROFILE_CYCLES'] ?? '5')
      .clamp(1, 10000);
  final budget = int.tryParse(
    Platform.environment['PETAL_RESUME_P95_MS'] ?? '',
  );
  final binding = WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    exit(1);
  };
  await glass.LiquidGlassWidgets.initialize(enablePerformanceMonitor: false);
  await ArtworkCache.initialize();
  MediaKit.ensureInitialized();
  final session = RetainedPlayer.instance;
  late final controller = session.controller;
  final player = session.player;
  final poster = await File(args.last).readAsBytes();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  var requests = 0;
  server.listen((request) {
    requests++;
    request.response.headers.contentType = ContentType('image', 'jpeg');
    request.response.add(poster);
    request.response.close();
  });
  final grid = ValueNotifier(false);
  final cards = <int>{};
  late ScrollPosition scroll;
  runApp(
    glass.LiquidGlassWidgets.wrap(
      adaptiveQuality: true,
      theme: const glass.GlassThemeData.ios27(),
      child: Sizer(
        builder: (_, _, _) => ShadcnApp(
          navigatorKey: PetalApp.rootNavigatorKey,
          home: Scaffold(
            child: ValueListenableBuilder<bool>(
              valueListenable: grid,
              builder: (_, showGrid, _) => showGrid
                  ? MediaShelf(
                      itemCount: 360,
                      scrollDirection: Axis.vertical,
                      itemBuilder: (context, index) {
                        cards.add(index);
                        scroll = Scrollable.of(context).position;
                        return MediaCard(
                          label: 'Title $index',
                          progress: .4,
                          imageUrl:
                              'http://127.0.0.1:${server.port}/$index.jpg',
                        );
                      },
                    )
                  : Video(
                      controller: controller,
                      controls: (state) =>
                          PlayerTheme(child: PlayerControls(state: state)),
                    ),
            ),
          ),
        ),
      ),
    ),
  );
  Timer(Duration(seconds: 40 + cycles * 4), () => exit(2));
  binding.addTimingsCallback(_frames.addAll);
  final timer = Timer.periodic(
    const Duration(milliseconds: 200),
    (_) => _sample(),
  );
  await binding.endOfFrame;
  print('PROFILE harnessFirstFrame_ms=${startup.elapsedMilliseconds}');
  final view = binding.platformDispatcher.views.first;
  print(
    'PROFILE window=${view.physicalSize.width}x${view.physicalSize.height} scale=${view.devicePixelRatio}',
  );
  await player.open(
    Media(
      File(args.first).absolute.uri.toString(),
      extras: {'offline': true, 'title': 'Profile'},
    ),
  );
  await player.stream.position.firstWhere((p) => p.inMilliseconds >= 500);
  await Future<void>.delayed(const Duration(seconds: 4));
  _report('warmup');
  await Future<void>.delayed(const Duration(seconds: 3));
  _report('playing');
  final native = player.platform as NativePlayer;
  print(
    'PROFILE dropsBeforeToggles=${await native.getProperty('frame-drop-count')}',
  );
  final resumes = <int>[];
  for (var i = 0; i < cycles; i++) {
    if (player.state.duration - player.state.position <
        const Duration(seconds: 2)) {
      throw StateError('Choose a longer clip for $cycles pause cycles');
    }
    await player.pause();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final paused = player.state.position;
    final advanced = player.stream.position.firstWhere((p) => p > paused);
    final watch = Stopwatch()..start();
    await player.play();
    await advanced.timeout(const Duration(seconds: 2));
    resumes.add(watch.elapsedMilliseconds);
    if ((i + 1) % 25 == 0) {
      print(
        'PROFILE cycles=${i + 1} currentRSS=${ProcessInfo.currentRss >> 20}MiB',
      );
      _report('cycle-batch');
    }
    await Future<void>.delayed(const Duration(milliseconds: 650));
  }
  _report('pause-resume');
  for (final key in [
    'hwdec-current',
    'video-codec',
    'estimated-vf-fps',
    'frame-drop-count',
    'decoder-frame-drop-count',
  ]) {
    print('PROFILE $key=${await native.getProperty(key)}');
  }
  print('PROFILE resumeToPosition_ms=$resumes');
  resumes.sort();
  final p95 = resumes[(resumes.length * .95).ceil() - 1];
  print('PROFILE resumeP95_ms=$p95 budget_ms=$budget');
  await player.stop();
  grid.value = true;
  await Future<void>.delayed(const Duration(seconds: 2));
  _report('grid-start');
  for (final target in [4800.0, 0.0]) {
    await scroll.animateTo(
      target,
      duration: const Duration(seconds: 4),
      curve: Curves.linear,
    );
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if ((scroll.pixels - target).abs() > 1) {
      throw StateError(
        'Scroll interrupted at ${scroll.pixels}, expected $target',
      );
    }
    _report('scroll-to-$target cards=${cards.length} requests=$requests');
    if (requests < cards.length) {
      print(
        'PROFILE incomplete artwork load: exclude from cold-load comparison',
      );
    }
  }
  timer.cancel();
  await server.close(force: true);
  await player.dispose();
  exit(budget != null && p95 > budget ? 3 : 0);
}
