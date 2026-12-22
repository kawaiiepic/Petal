import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/models/stream_item.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class PlaybackRecoveryOverlay extends StatelessWidget {
  final VoidCallback retry, findSources, close;
  final ValueChanged<StreamItem> choose;
  final List<StreamItem>? sources;
  final bool offline, loading;
  final bool transferring;
  const PlaybackRecoveryOverlay({
    super.key,
    required this.retry,
    required this.findSources,
    required this.close,
    required this.choose,
    required this.offline,
    required this.loading,
    this.sources,
    this.transferring = false,
  });
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.background.withValues(alpha: .94),
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            child: PetalCard(padding: const EdgeInsets.all(20), child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                const Icon(LucideIcons.triangleAlert, size: 32),
                Text(
                  transferring ? 'Couldn’t continue here' : 'Playback interrupted',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                ),
                Text(
                  transferring ? 'Check that the other device still has this title open, then retry.'
                      : 'Your position, volume, and playback preferences are kept.',
                  textAlign: TextAlign.center,
                ),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    PetalButton.primary(
                      onPressed: loading ? null : retry,
                      child: const Text('Retry source'),
                    ),
                    if (!offline)
                      PetalButton.outline(
                        onPressed: loading ? null : findSources,
                        child: const Text('Choose another source'),
                      ),
                    PetalButton.ghost(
                      onPressed: close,
                      child: const Text('Close player'),
                    ),
                  ],
                ),
                if (loading) const PetalActivityIndicator(),
                if (sources != null && sources!.isEmpty)
                  const Text(
                    'No other playable sources found. Retry or check your add-ons.',
                  ),
                if (sources != null)
                  for (final source in sources!)
                    PetalButton.outline(
                      onPressed: () => choose(source),
                      child: Text(
                        '${source.name}\n${source.title}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
              ],
            )),
          ),
        ),
      ),
    ),
  );
}
