import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/api/offline_progress_sync.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class OfflineSyncCard extends StatefulWidget {
  const OfflineSyncCard({super.key});
  @override
  State<OfflineSyncCard> createState() => _OfflineSyncCardState();
}

class _OfflineSyncCardState extends State<OfflineSyncCard> {
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    OfflineProgressSync.instance.load();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted)
        showToast(
          context: context,
          builder: (_, _) => const Text('Could not update offline sync.'),
        );
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final sync = OfflineProgressSync.instance;
    return ListenableBuilder(
      listenable: sync,
      builder: (_, _) => PetalCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Sync offline watch progress',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  PetalSwitch(
                    value: sync.enabled,
                    onChanged: _busy
                        ? null
                        : (v) => _run(() => sync.setEnabled(v)),
                  ),
                ],
              ),
              Text(
                'Select a profile before watching offline. When you reconnect, Petal sends progress to that profile. Turning sync off clears pending updates.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.mutedForeground,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
              if (sync.enabled || sync.pending > 0)
                Text(
                  sync.pending == 0
                      ? 'Up to date'
                      : '${sync.pending} pending ${sync.pending == 1 ? 'update' : 'updates'}',
                ),
              if (sync.lastError != null) Text(sync.lastError!),
              if (sync.enabled)
                PetalButton.outline(
                  onPressed: _busy ? null : () => _run(sync.sync),
                  child: Text(_busy ? 'Syncing…' : 'Sync now'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
