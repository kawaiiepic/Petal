import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/ios/petal_status.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

String adminDate(Object? value) {
  final time = value is num
      ? DateTime.fromMillisecondsSinceEpoch(
          value.toInt() * 1000,
          isUtc: true,
        ).toLocal()
      : DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (time == null) return 'Unknown';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  String two(int n) => n.toString().padLeft(2, '0');
  return '${months[time.month - 1]} ${time.day}, ${time.year} · ${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
}

class AdminScaffold extends StatelessWidget {
  const AdminScaffold({
    super.key,
    required this.title,
    required this.allowed,
    required this.busy,
    required this.onRefresh,
    required this.header,
    required this.count,
    required this.itemBuilder,
    required this.section,
    this.onMore,
    this.empty,
    this.error,
  });
  final String title;
  final bool allowed, busy;
  final VoidCallback onRefresh;
  final Widget header;
  final int count;
  final IndexedWidgetBuilder itemBuilder;
  final Object section;
  final VoidCallback? onMore;
  final Widget? empty;
  final String? error;

  @override
  Widget build(BuildContext context) => Scaffold(
    headers: [PetalNavigationBar(title: Text(title))],
    child: !allowed
        ? const Center(
            child: PetalStatus(
              icon: LucideIcons.lock,
              title: 'Administrator access required',
            ),
          )
        : SafeArea(
            top: false,
            bottom: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView.builder(
                  key: ValueKey(section),
                  padding: EdgeInsets.fromLTRB(
                    16,
                    12,
                    16,
                    24 + DockClearance.of(context),
                  ),
                  itemCount: count + 2,
                  itemBuilder: (context, index) {
                    if (index == 0)
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 10,
                          children: [
                            header,
                            if (busy && count > 0)
                              const LinearProgressIndicator(),
                            if (error != null && count > 0 && onMore == null)
                              Semantics(
                                liveRegion: true,
                                child: AdminCaption(error!),
                              ),
                          ],
                        ),
                      );
                    if (index <= count)
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: itemBuilder(context, index - 1),
                      );
                    if (busy)
                      return const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: PetalActivityIndicator()),
                      );
                    if (error != null && (count == 0 || onMore != null))
                      return PetalStatus(
                        icon: LucideIcons.wifiOff,
                        title: error!,
                        action: PetalButton.secondary(
                          onPressed: onMore ?? onRefresh,
                          child: const Text('Try again'),
                        ),
                      );
                    if (onMore != null)
                      return PetalButton.outline(
                        onPressed: onMore,
                        child: const Text('Load more'),
                      );
                    return count == 0 && empty != null
                        ? empty!
                        : const SizedBox.shrink();
                  },
                ),
              ),
            ),
          ),
  );
}

class AdminCaption extends StatelessWidget {
  const AdminCaption(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: 14,
      height: 1.35,
      color: Theme.of(context).colorScheme.mutedForeground,
    ),
  );
}

class AdminHeading extends StatelessWidget {
  const AdminHeading(this.title, {super.key, required this.refresh});
  final String title;
  final VoidCallback? refresh;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      PetalIconButton(
        icon: const Icon(
          LucideIcons.refreshCw,
          semanticLabel: 'Refresh',
          size: 18,
        ),
        onPressed: refresh,
      ),
    ],
  );
}
