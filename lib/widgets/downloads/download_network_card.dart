import 'package:petal/api/download_manager.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/library/library_panel.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class DownloadNetworkCard extends StatelessWidget {
  const DownloadNetworkCard({super.key});

  @override
  Widget build(BuildContext context) => LibraryPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MergeSemantics(
          child: Row(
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
        ),
        if (BackendApi.profileCacheKey != null) MergeSemantics(child: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(spacing: 12, children: [
            const Icon(LucideIcons.download, size: 20),
            const Expanded(child: Text('Download the next episode after watching online (one profile per device)')),
            ValueListenableBuilder(valueListenable: DownloadManager.smartProfile,
              builder: (_, profile, _) => PetalSwitch(value: profile == BackendApi.profileCacheKey, onChanged: DownloadManager.setSmartDownloads)),
          ]),
        )),
        ValueListenableBuilder(
          valueListenable: DownloadManager.waitingForWifi,
          builder: (context, waiting, _) => waiting
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    'Waiting for Wi-Fi. Downloads will resume automatically.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.mutedForeground,
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    ),
  );
}
