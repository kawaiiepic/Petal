import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/upcoming_item.dart';
import 'package:petal/widgets/media/media_artwork.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class ReleaseTile extends StatelessWidget {
  const ReleaseTile({super.key, required this.item});

  final UpcomingItem item;

  @override
  Widget build(BuildContext context) {
    final movie = item.type == MediaType.movie;
    final largeText = MediaQuery.textScalerOf(context).scale(15) > 20;
    final episodeTitle = item.episodeName.trim();
    final colors = Theme.of(context).colorScheme;
    return PetalButton.card(
      onPressed: () => context.push(
        movie
            ? '/movie?tmdb=${item.tmdbId}'
            : '/episode?tmdb=${item.tmdbId}&s=${item.season}&e=${item.episode}',
      ),
      child: Row(
        spacing: 10,
        children: [
          if (!largeText)
            if (item.image != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 52,
                  height: 34,
                  child: MediaArtwork(imageUrl: item.image),
                ),
              )
            else
              Icon(movie ? LucideIcons.film : LucideIcons.tv, size: 20),
          Expanded(
            child: DefaultTextStyle(
              style: TextStyle(color: colors.foreground),
              maxLines: largeText ? null : 2,
              overflow: largeText
                  ? TextOverflow.visible
                  : TextOverflow.ellipsis,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.showName,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    movie
                        ? 'Movie premiere'
                        : 'S${item.season} · E${item.episode}${episodeTitle.isEmpty ? '' : ' · $episodeTitle'}',
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Icon(LucideIcons.chevronRight, size: 16),
        ],
      ),
    );
  }
}
