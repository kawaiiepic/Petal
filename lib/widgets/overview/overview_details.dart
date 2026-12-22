import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class OverviewDetails extends StatelessWidget {
  const OverviewDetails({
    super.key,
    required this.facts,
    required this.overview,
    required this.genres,
    required this.rating,
    required this.affinity,
    this.onSource,
    this.sourceLabel = 'Source',
    this.onDownload,
    this.tagline,
    this.director,
    this.downloading = false,
  });
  final List<String> facts, genres;
  final String overview, sourceLabel;
  final String? tagline, director;
  final double rating;
  final Widget affinity;
  final VoidCallback? onSource, onDownload;
  final bool downloading;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (facts.isNotEmpty || rating > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 6,
              children: [
                if (rating > 0)
                  Text(
                    'TMDB ${rating.toStringAsFixed(1)}/10',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                for (final fact in facts)
                  Text(
                    fact,
                    style: TextStyle(
                      fontSize: 14,
                      color: colors.mutedForeground,
                    ),
                  ),
              ],
            ),
          ),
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
        if (overview.trim().isNotEmpty)
          Padding(
            padding: EdgeInsets.only(
              top: tagline?.trim().isNotEmpty == true ? 8 : 16,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Text(
                overview,
                style: const TextStyle(fontSize: 16, height: 1.45),
              ),
            ),
          ),
        if (genres.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              genres.join(' · '),
              style: TextStyle(
                fontSize: 14,
                height: 1.35,
                fontWeight: FontWeight.w500,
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
