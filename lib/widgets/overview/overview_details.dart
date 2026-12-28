import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Source and download controls with the personal match for a title.
class OverviewDetails extends StatelessWidget {
  const OverviewDetails({
    super.key,
    required this.affinity,
    this.onSource,
    this.sourceLabel = 'Source',
    this.onDownload,
    this.tagline,
    this.director,
    this.downloading = false,
  });
  final String sourceLabel;
  final String? tagline, director;
  final Widget affinity;
  final VoidCallback? onSource, onDownload;
  final bool downloading;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (onSource != null || onDownload != null)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (onSource != null)
                PetalButton.secondary(
                  leading: const Icon(LucideIcons.server, size: 17),
                  onPressed: onSource,
                  child: Text(sourceLabel),
                ),
              if (onDownload != null)
                PetalButton.secondary(
                  leading: downloading
                      ? const PetalActivityIndicator(size: 17)
                      : const Icon(LucideIcons.download, size: 17),
                  onPressed: downloading ? null : onDownload,
                  child: Text(downloading ? 'Queueing…' : 'Download'),
                ),
            ],
          ),
        affinity,
        if (tagline?.trim().isNotEmpty == true)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              tagline!,
              style: TextStyle(
                fontSize: 15,
                height: 1.35,
                fontStyle: FontStyle.italic,
                color: colors.mutedForeground,
              ),
            ),
          ),
        if (director?.trim().isNotEmpty == true)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Directed by $director',
              style: TextStyle(fontSize: 14, color: colors.mutedForeground),
            ),
          ),
      ],
    );
  }
}
