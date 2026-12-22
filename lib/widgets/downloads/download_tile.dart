import 'package:go_router/go_router.dart';
import 'package:petal/utils/watch_progress.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/utils/byte_format.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/models/downloads/download_entry.dart';
import 'package:petal/models/downloads/download_status.dart';
import 'package:petal/widgets/downloads/download_context_menu.dart';
import 'package:petal/widgets/library/library_panel.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class DownloadTile extends StatelessWidget {
  final DownloadEntry entry;
  final bool canMoveEarlier;
  const DownloadTile({
    super.key,
    required this.entry,
    this.canMoveEarlier = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final resume = WatchProgress.isPartial(entry.playbackProgress);
    final saved = entry.status == DownloadStatus.done;
    final running = entry.status == DownloadStatus.running;
    final known = entry.totalBytes > 0;
    final showTransfer =
        running ||
        (entry.status == DownloadStatus.paused &&
            known &&
            entry.downloadedBytes > 0);
    final size = formatBytes(entry.downloadedBytes);
    return DownloadContextMenu(
      entry: entry,
      child: LibraryPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Row(
              spacing: 10,
              children: [
                Icon(
                  entry.status == DownloadStatus.done
                      ? LucideIcons.circleCheck
                      : LucideIcons.arrowDownToLine,
                  size: 20,
                  color: colors.primary,
                ),
                Expanded(
                  child: Text(
                    entry.displayTitle,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                PetalIconButton(
                  icon: Icon(
                    LucideIcons.trash,
                    semanticLabel: 'Delete download: ${entry.displayName}',
                  ),
                  onPressed: () =>
                      DownloadContextMenu.confirmRemoval(context, entry),
                ),
              ],
            ),
            if (entry.episodeLabel != null) Text(entry.episodeLabel!),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(_statusText(entry)),
                if (entry.downloadedBytes > 0 || known)
                  Text(
                    !saved && known
                        ? '$size of ${formatBytes(entry.totalBytes)}'
                        : size,
                    style: TextStyle(color: colors.mutedForeground),
                  ),
              ],
            ),
            if (showTransfer || (saved && resume))
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 6,
                  width: double.infinity,
                  child: running && !known
                      ? const LinearProgressIndicator()
                      : ColoredBox(
                          color: colors.foreground.withValues(alpha: .14),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor:
                                (saved
                                        ? entry.playbackProgress
                                        : entry.progress)
                                    .clamp(0, 1),
                            child: ColoredBox(color: colors.primary),
                          ),
                        ),
                ),
              ),
            if (entry.status == DownloadStatus.failed ||
                entry.status == DownloadStatus.unavailable)
              Wrap(
                spacing: 8,
                children: [
                  PetalButton.outline(
                    onPressed: () => DownloadManager.retry(entry.id),
                    child: const Text('Retry download'),
                  ),
                  PetalButton.ghost(
                    onPressed: () => context.push(
                      entry.isShow
                          ? '/streams?show=${entry.tmdbId}&s=${entry.season}&e=${entry.episode}&download=1'
                          : '/streams?movie=${entry.tmdbId}&download=1',
                    ),
                    child: const Text('Choose source'),
                  ),
                ],
              ),
            if (entry.status == DownloadStatus.queued ||
                entry.status == DownloadStatus.running)
              Wrap(
                spacing: 8,
                children: [
                  PetalButton.outline(
                    onPressed: () => DownloadManager.pause(entry.id),
                    child: const Text('Pause'),
                  ),
                  if (entry.status == DownloadStatus.queued && canMoveEarlier)
                    PetalButton.ghost(
                      onPressed: () => DownloadManager.moveEarlier(entry.id),
                      child: const Text('Move earlier'),
                    ),
                ],
              ),
            if (entry.status == DownloadStatus.paused)
              PetalButton.outline(
                onPressed: () => DownloadManager.resume(entry.id),
                child: const Text('Resume download'),
              ),
            if (entry.status == DownloadStatus.done && entry.path != null)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  PetalButton.primary(
                    leading: const Icon(LucideIcons.play, size: 16),
                    onPressed: () => DownloadContextMenu.play(context, entry),
                    child: Text(resume ? 'Resume' : 'Play'),
                  ),
                  if (resume)
                    PetalButton.ghost(
                      onPressed: () => DownloadContextMenu.play(
                        context,
                        entry,
                        restart: true,
                      ),
                      child: const Text('Play from start'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  String _statusText(DownloadEntry entry) {
    switch (entry.status) {
      case DownloadStatus.queued:
        return 'Queued';
      case DownloadStatus.paused:
        return entry.downloadedBytes > 0 && entry.totalBytes > 0
            ? 'Paused at ${(entry.progress * 100).clamp(0, 100).floor()}%'
            : 'Paused';
      case DownloadStatus.running:
        if (entry.totalBytes <= 0) return 'Downloading…';
        return 'Downloading ${(entry.progress * 100).clamp(0, 100).floor()}%';
      case DownloadStatus.done:
        if (WatchProgress.isPartial(entry.playbackProgress)) {
          return '${(entry.playbackProgress * 100).round()}% watched';
        }
        return WatchProgress.isWatched(entry.playbackProgress)
            ? 'Watched'
            : 'Ready to play';
      case DownloadStatus.failed:
        return entry.error ?? 'Download failed';
      case DownloadStatus.unavailable:
        return 'No downloadable source available.';
    }
  }
}
