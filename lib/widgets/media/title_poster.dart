import 'package:go_router/go_router.dart';
import 'package:petal/api/api.dart';
import 'package:petal/models/media_card_target.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// A captioned poster for both catalog results and filmographies.
class TitlePoster extends StatelessWidget {
  const TitlePoster({
    super.key,
    required this.id,
    required this.type,
    required this.title,
    this.posterPath,
    this.year,
    this.character,
  });
  final int id;
  final MediaType type;
  final String title;
  final String? posterPath, character;
  final int? year;

  @override
  Widget build(BuildContext context) {
    final path = posterPath?.trim() ?? '';
    final name = title.trim().isEmpty ? 'Untitled' : title.trim();
    final kind = type == MediaType.movie ? 'Movie' : 'TV show';
    final details = [
      if (year != null && year! > 0) '$year',
      character?.trim().isNotEmpty == true ? character!.trim() : kind,
    ].join(' · ');
    void open() => context.push('/${type.toTmdbSafe}?tmdb=$id');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 2 / 3,
          child: MediaCard(
            label: name,
            semanticLabel:
                '$name, $kind${year != null && year! > 0 ? ', $year' : ''}${character?.isNotEmpty == true ? ', as $character' : ''}',
            imageUrl: path.isEmpty
                ? null
                : Api.proxyImage(
                    path.startsWith('https://')
                        ? path
                        : 'https://image.tmdb.org/t/p/w342$path',
                  ),
            showTitleOnArtworkError: true,
            target: MediaCardTarget(tmdbId: id, type: type),
            onTap: open,
          ),
        ),
        ExcludeSemantics(
          child: GestureDetector(
            onTap: open,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (path.isNotEmpty)
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  Text(
                    details,
                    maxLines: path.isEmpty ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      color: Theme.of(context).colorScheme.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
