# Petal performance checks

Run `flutter test benchmark/metadata_lookup_test.dart` to time cached model reads. This is not a frame-rate benchmark.

## Linux playback and grid profile

Run on a graphical Linux desktop with FFmpeg and the normal Petal build dependencies. This builds a separate profile entry point, not the release app. Keep the window visible, with the same size, display scaling and other GPU workloads between runs.

```sh
work=$(mktemp -d)
ffmpeg -v error -f lavfi -i testsrc2=size=780x1040 -frames:v 1 "$work/poster.jpg"
ffmpeg -v error -f lavfi -i testsrc2=size=1920x1080:rate=60 -t 18 -an -c:v libx264 -preset veryfast -crf 23 "$work/clip.mp4"
flutter build linux --profile -t benchmark/linux_profile.dart
XDG_CACHE_HOME="$work/cache" XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" \
  build/linux/x64/profile/bundle/blssmpetal "$work/clip.mp4" "$work/poster.jpg"
```

The harness uses the retained native player, offline controls, `MediaShelf` and `MediaCard`. It serves the JPEG at distinct loopback URLs to exercise cold and return scrolling without signing in. It does not measure external network buffering, audio synchronization, backend activity or the entire dashboard. Discard runs with Flutter errors or missing artwork. Repeat runs before drawing conclusions about small timing differences.

On Wayland, build with CMake 3.18+ to include Petal's EGL initialization for the pinned `media_kit_video` plugin. Look for `H/W rendering with isolated EGL context` in the log. `hwdec-current` reports **decoding**, not texture rendering. For an A/B check, prefix the same launch command with `PETAL_VIDEO_SOFTWARE=1` and verify `S/W rendering` instead. This switch does not disable hardware decoding. X11 retains the upstream initialization path. Recheck both paths after Flutter or media_kit upgrades.

For a longer regression run, use a longer silent clip and the same profile build:

```sh
ffmpeg -v error -stream_loop 4 -i "$work/clip.mp4" -c copy "$work/long.mp4"
XDG_CACHE_HOME="$work/cache-long" XDG_DATA_HOME="$work/data-long" XDG_CONFIG_HOME="$work/config-long" \
  PETAL_PROFILE_CYCLES=75 PETAL_RESUME_P95_MS=100 \
  build/linux/x64/profile/bundle/blssmpetal "$work/long.mp4" "$work/poster.jpg"
```

Choose a device-specific p95 budget. Exceeding it exits with status 3; no budget is imposed by default. `harnessFirstFrame_ms` starts at Dart main, not process launch or a real authenticated Home startup. Every 25 cycles the harness reports current RSS and resets its frame samples. An increasing high-water mark alone does not prove a leak.

- `resumeToPosition_ms` measures the first advancing player timestamp after play, **not** presentation latency. Subtract `dropsBeforeToggles` from the final mpv frame-drop count for the five pause cycles.
- Flutter frame timings describe UI work, not individual native video frames. A static overlay can report zero Flutter frames during playback. Timing batches can cross phase boundaries. `over16ms` counts frames with build or raster time above 16.67 ms.
- RSS and Flutter's decoded image cache are sampled every 200 ms. Cache bytes are not total GPU memory. `systemGPU` is device-wide utilization if available, not Petal's share.
