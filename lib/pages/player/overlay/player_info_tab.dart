import 'package:media_kit/media_kit.dart';
import 'package:petal/models/tmdb/tmdb_episode.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/pages/player/overlay/player_glass_panel.dart';
import 'package:petal/pages/player/overlay/player_tab.dart';
import 'package:petal/utils/media_formatting.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/media/media_artwork.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Opens what is playing: artwork, synopsis, facts and a way to start over.
/// Pass [show] for an episode, or [movie].
class PlayerInfoTab extends StatelessWidget {
  const PlayerInfoTab({super.key, required this.player, this.show, this.movie});
  final Player player;
  final Future<(TmdbShow, TmdbEpisode)>? show;
  final Future<TmdbMovie>? movie;

  @override
  Widget build(BuildContext context) => PlayerTab(
    label: 'Info',
    onTap: () => showPlayerGlassPanel<void>(
      context,
      title: 'Info',
      maxWidth: 520,
      builder: (_) => FutureBuilder<Object>(
        future: show ?? movie,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text('Could not load information for this title.');
          }
          return switch (snapshot.data) {
            (final TmdbShow show, final TmdbEpisode episode) => _details(
              context,
              title: episode.name,
              caption:
                  '${show.name} · S${episode.seasonNumber}, E${episode.episodeNumber}',
              image: episode.stillUrl ?? show.backdropUrl,
              overview: episode.overview,
              facts: [
                show.genres.firstOrNull?.name,
                episode.airDate == null ? null : episode.releaseLabel,
                if (episode.runtime > 0)
                  MediaFormatting.formatRuntime(episode.runtime),
              ],
            ),
            final TmdbMovie movie => _details(
              context,
              title: movie.title,
              image: movie.backdropPath == null
                  ? null
                  : 'https://image.tmdb.org/t/p/w780${movie.backdropPath}',
              overview: movie.overview,
              facts: [
                movie.genres.firstOrNull?.name,
                if (movie.releaseDate != null) '${movie.releaseDate!.year}',
                if ((movie.runtime ?? 0) > 0)
                  MediaFormatting.formatRuntime(movie.runtime!),
              ],
            ),
            _ => const Center(child: PetalActivityIndicator()),
          };
        },
      ),
    ),
  );

  Widget _details(
    BuildContext context, {
    required String title,
    String? caption,
    String? image,
    required String overview,
    required List<String?> facts,
  }) {
    final muted = TextStyle(
      fontSize: 13,
      color: Theme.of(context).colorScheme.mutedForeground,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        if (image != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: MediaArtwork(imageUrl: image),
            ),
          ),
        if (caption != null) Text(caption, style: muted),
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        if (overview.trim().isNotEmpty)
          Text(overview, style: const TextStyle(fontSize: 14, height: 1.4)),
        Text(facts.nonNulls.join(' · '), style: muted),
        PetalButton.secondary(
          leading: const Icon(LucideIcons.rotateCcw, size: 16),
          onPressed: () {
            player.seek(Duration.zero);
            closePlayerPanel(context);
          },
          child: const Text('From Beginning'),
        ),
      ],
    );
  }
}
