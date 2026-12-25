import 'dart:async';

import 'package:media_kit/media_kit.dart';
import 'package:petal/api/intro_database.dart';
import 'package:petal/api/playback_preferences.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

String? skipLabel(String title) => switch (title.trim().toLowerCase()) {
  'opening' || 'opening credits' || 'intro' || 'op' => 'intro',
  'recap' || 'previously' || 'previously on' => 'recap',
  'ending credits' || 'end credits' || 'credits' || 'ed' => 'credits',
  _ => null,
};

class ChapterSkip extends StatefulWidget {
  final Player player;
  final ChapterMode mode;
  /// Used when the file has no labeled intro chapter.
  final Future<List<SkipRange>> Function()? lookup;
  const ChapterSkip({super.key, required this.player, required this.mode, this.lookup});
  @override
  State<ChapterSkip> createState() => _ChapterSkipState();
}

class _ChapterSkipState extends State<ChapterSkip> {
  final _ranges = <SkipRange>[];
  final _skipped = <SkipRange>{};
  StreamSubscription<Duration>? _position;
  SkipRange? _visible;
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      // Also keeps ranges from an earlier file out while this one opens.
      if (widget.player.state.duration <= Duration.zero) {
        await widget.player.stream.duration
            .firstWhere((d) => d > Duration.zero)
            .timeout(const Duration(seconds: 30));
      }
      if (!mounted) return;
      await _chapters();
      if (mounted && !_ranges.any((r) => r.label == 'intro')) {
        final known = {for (final r in _ranges) r.label};
        final found = await widget.lookup?.call() ?? const <SkipRange>[];
        if (!mounted) return;
        _ranges.addAll(found.where((r) => !known.contains(r.label) &&
            r.end <= widget.player.state.duration));
      }
      if (!mounted || _ranges.isEmpty) return;
      _position = widget.player.stream.position.listen(_update);
      _update(widget.player.state.position);
    } catch (_) {
      // Skipping is optional.
    }
  }

  Future<void> _chapters() async {
    final platform = widget.player.platform;
    if (platform is! NativePlayer) return;
    try {
      final count =
          int.tryParse(await platform.getProperty('chapter-list/count')) ?? 0;
      if (count < 2 || count > 150) return;
      for (int i = 0; mounted && i < count - 1; i++) {
        final label = skipLabel(
          await platform.getProperty('chapter-list/$i/title'),
        );
        if (label == null || !mounted) continue;
        final start = double.tryParse(
          await platform.getProperty('chapter-list/$i/time'),
        );
        final end = double.tryParse(
          await platform.getProperty('chapter-list/${i + 1}/time'),
        );
        if (start == null ||
            end == null ||
            !start.isFinite ||
            !end.isFinite ||
            start < 0 ||
            end <= start ||
            end - start > 600 ||
            end * 1000 > widget.player.state.duration.inMilliseconds)
          continue;
        _ranges.add((
          start: Duration(milliseconds: (start * 1000).round()),
          end: Duration(milliseconds: (end * 1000).round()),
          label: label,
        ));
      }
    } catch (_) {
      /* No usable chapter table on this platform. */
    }
  }

  void _update(Duration position) {
    if (!mounted) return;
    var range = _ranges
        .where((r) => position >= r.start && position < r.end)
        .firstOrNull;
    if (range != null &&
        widget.mode == ChapterMode.skip &&
        widget.player.state.playing &&
        _skipped.add(range)) {
      unawaited(widget.player.seek(range.end).catchError((Object _) {}));
      range = null;
    }
    if (_visible != range) setState(() => _visible = range);
  }

  @override
  void dispose() {
    _position?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final range = _visible;
    if (range == null) return const SizedBox.shrink();
    return PetalButton.primary(
      onPressed: () => widget.player.seek(range.end),
      child: Text('Skip ${range.label}'),
    );
  }
}
