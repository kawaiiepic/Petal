import 'package:go_router/go_router.dart';
import 'package:petal/models/media_card_target.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/recommended_movie.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:petal/widgets/overview/recommendation_metadata_overlay.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class MovieRecommendationCard extends StatelessWidget {
  final RecommendedMovie? movie;
  const MovieRecommendationCard({super.key, required this.movie});

  @override
  Widget build(BuildContext context) {
    final movie = this.movie;
    if (movie == null) return const MediaCard(isLoading: true);
    return MediaCard(
      label: movie.title,
      showTitleOnArtworkError: true,
      primaryActionLabel: 'View title',
      imageUrl: movie.posterPath == null
          ? null
          : 'https://image.tmdb.org/t/p/w342${movie.posterPath}',
      target: MediaCardTarget(tmdbId: movie.id, type: MediaType.movie),
      onTap: () => context.push('/movie?tmdb=${movie.id}'),
      overlay: RecommendationMetadataOverlay(
        rating: movie.voteAverage,
        year: movie.releaseDate?.year,
      ),
    );
  }
}
