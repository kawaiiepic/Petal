import 'package:go_router/go_router.dart';
import 'package:petal/models/media_card_target.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/recommended_show.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:petal/widgets/overview/recommendation_metadata_overlay.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class ShowRecommendationCard extends StatelessWidget {
  final RecommendedShow? show;
  const ShowRecommendationCard({super.key, required this.show});

  @override
  Widget build(BuildContext context) {
    final show = this.show;
    if (show == null) return const MediaCard(isLoading: true);
    return MediaCard(
      label: show.name,
      showTitleOnArtworkError: true,
      primaryActionLabel: 'View title',
      imageUrl: show.posterPath == null
          ? null
          : 'https://image.tmdb.org/t/p/w342${show.posterPath}',
      target: MediaCardTarget(tmdbId: show.id, type: MediaType.show),
      onTap: () => context.push('/series?tmdb=${show.id}'),
      overlay: RecommendationMetadataOverlay(
        rating: show.voteAverage,
        year: show.firstAirDate?.year,
      ),
    );
  }
}
