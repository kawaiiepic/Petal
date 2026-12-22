import 'package:flutter/cupertino.dart' as ios;
import 'package:go_router/go_router.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/models/downloads/download_entry.dart';
import 'package:petal/models/downloads/download_status.dart';
import 'package:petal/models/stream_item.dart';
import 'package:petal/utils/watch_progress.dart';
import 'package:petal/widgets/ios/ios_context_menu.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class DownloadContextMenu extends StatelessWidget {
  final DownloadEntry entry;
  final Widget child;
  const DownloadContextMenu({
    super.key,
    required this.entry,
    required this.child,
  });

  static Future<void> confirmRemoval(
    BuildContext context,
    DownloadEntry entry,
  ) async {
    final saved = entry.status == DownloadStatus.done;
    final confirmed = await ios.showCupertinoDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialog) => ios.CupertinoAlertDialog(
        title: Text(saved ? 'Delete download?' : 'Remove download?'),
        content: Text(
          saved
              ? '“${entry.displayName}” will no longer be available offline on this device.'
              : 'This removes “${entry.displayName}” from the queue and deletes any partial file.',
        ),
        actions: [
          ios.CupertinoDialogAction(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Cancel'),
          ),
          ios.CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(saved ? 'Delete' : 'Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await DownloadManager.remove(entry.id);
    } catch (_) {
      if (context.mounted) {
        showToast(
          context: context,
          builder: (_, _) => const Text('Could not remove the download.'),
        );
      }
    }
  }

  static void play(
    BuildContext context,
    DownloadEntry entry, {
    bool restart = false,
  }) {
    if (entry.path == null || entry.status != DownloadStatus.done) return;
    final progress = restart || !WatchProgress.isPartial(entry.playbackProgress)
        ? 0
        : entry.playbackProgress;
    final route =
        '/player?media=${entry.tmdbId}${entry.isShow ? '&s=${entry.season}&e=${entry.episode}' : ''}&p=$progress';
    context.push(
      route,
      extra: StreamItem.localFile(
        path: entry.path!,
        title: entry.displayName,
        download: entry,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PetalContextMenu(
    items: [
      if (entry.status == DownloadStatus.done && entry.path != null)
        MenuButton(
          leading: const Icon(LucideIcons.play),
          child: Text(
            WatchProgress.isPartial(entry.playbackProgress)
                ? 'Resume playback'
                : 'Play download',
          ),
          onPressed: (_) => play(context, entry),
        ),
      if (entry.status == DownloadStatus.done &&
          entry.path != null &&
          WatchProgress.isPartial(entry.playbackProgress))
        MenuButton(
          leading: const Icon(LucideIcons.rotateCcw),
          child: const Text('Play from start'),
          onPressed: (_) => play(context, entry, restart: true),
        ),
      MenuButton(
        leading: const Icon(LucideIcons.info),
        child: Text(entry.isShow ? 'View show' : 'View movie'),
        onPressed: (_) => context.push(
          '/${entry.isShow ? 'series' : 'movie'}?tmdb=${entry.tmdbId}',
        ),
      ),
      const MenuDivider(),
      MenuButton(
        leading: const Icon(LucideIcons.trash),
        child: const Text('Delete download'),
        onPressed: (_) => confirmRemoval(context, entry),
      ),
    ],
    child: child,
  );
}
