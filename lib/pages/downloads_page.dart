import 'package:petal/widgets/ios/petal_status.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/widgets/library/library_page_frame.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/models/downloads/download_entry.dart';
import 'package:petal/models/downloads/download_status.dart';
import 'package:petal/widgets/downloads/download_storage_card.dart';
import 'package:petal/widgets/downloads/download_tile.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/library/library_page_header.dart';
import 'package:petal/widgets/library/library_panel.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class DownloadsPage extends StatefulWidget {
  const DownloadsPage({super.key});

  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> {
  @override
  void initState() {
    super.initState();
    DownloadManager.load().then((_) => DownloadManager.refreshMetadata());
  }

  @override
  Widget build(BuildContext context) => LibraryPageFrame(
    header: const LibraryPageHeader(
      title: 'Downloads',
      description: 'Watch saved movies and episodes without a connection.',
      icon: LucideIcons.download,
    ),
    child: ValueListenableBuilder(
      valueListenable: DownloadManager.items,
      builder: (context, items, _) {
        final saved = items
            .where((item) => item.status == DownloadStatus.done)
            .toList();
        final queue = items
            .where((item) => item.status != DownloadStatus.done)
            .toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            DownloadStorageCard(
              key: ValueKey((saved.length, queue.length)),
              savedCount: saved.length,
            ),
            const SizedBox(height: 8),
            LibraryPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    spacing: 12,
                    children: [
                      const Icon(LucideIcons.wifi, size: 20),
                      const Expanded(child: Text('Download on Wi-Fi only')),
                      ValueListenableBuilder(
                        valueListenable: DownloadManager.wifiOnly,
                        builder: (context, value, _) => PetalSwitch(
                          value: value,
                          onChanged: DownloadManager.setWifiOnly,
                        ),
                      ),
                    ],
                  ),
                  ValueListenableBuilder(
                    valueListenable: DownloadManager.waitingForWifi,
                    builder: (context, waiting, _) => waiting
                        ? Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              'Waiting for Wi-Fi. Downloads will resume automatically.',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .mutedForeground,
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
            ..._group('Download queue', queue),
            ..._group('Available offline', saved),
            if (items.isEmpty)
              PetalStatus(
                icon: LucideIcons.download,
                title: 'No downloads yet',
                message: 'Choose a movie or episode, then tap Download to watch it offline.',
                action: PetalButton.primary(
                  leading: const Icon(LucideIcons.search, size: 18),
                  onPressed: () => context.go('/search'),
                  child: const Text('Find something to watch'),
                ),
              ),
          ],
        );
      },
    ),
  );

  Iterable<Widget> _group(String label, List<DownloadEntry> entries) sync* {
    if (entries.isEmpty) return;
    yield Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Semantics(
        header: true,
        child: Row(
          spacing: 10,
          children: [
            Flexible(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            PetalCountBadge(child: Text('${entries.length}')),
          ],
        ),
      ),
    );
    var hasQueued = false;
    for (final entry in entries) {
      yield Padding(
        key: ValueKey(entry.id),
        padding: const EdgeInsets.only(bottom: 8),
        child: DownloadTile(entry: entry, canMoveEarlier: hasQueued),
      );
      if (entry.status == DownloadStatus.queued) hasQueued = true;
    }
  }
}
