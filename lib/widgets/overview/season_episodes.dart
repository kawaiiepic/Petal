import 'dart:math' as math;

import 'package:flutter/services.dart' show TextInputAction;
import 'package:petal/models/tmdb/tmdb_season.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/media/media_shelf.dart';
import 'package:petal/widgets/overview/episode_portrait_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Keep a failed season request local to the episode row. A new request must
/// never leave the previous season's cards under the new season label.
class SeasonEpisodes extends StatelessWidget {
  const SeasonEpisodes({
    super.key,
    required this.tmdbId,
    required this.season,
    required this.onRetry,
    this.fallbackImage,
    this.currentEpisode,
  });

  final int tmdbId;
  final Future<TmdbSeason>? season;
  final VoidCallback onRetry;
  final String? fallbackImage;

  /// The next episode to play. The row opens there.
  final int? currentEpisode;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: season,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const SizedBox(
          height: EpisodePortraitCard.artworkHeight,
          child: Center(child: PetalActivityIndicator()),
        );
      }
      if (snapshot.hasError) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            const Text('Could not load episodes for this season.'),
            PetalButton.secondary(
              onPressed: onRetry,
              leading: const Icon(LucideIcons.refreshCw, size: 16),
              child: const Text('Retry episodes'),
            ),
          ],
        );
      }
      final data = snapshot.requireData;
      if (data.episodes.isEmpty) {
        return const Text('No episodes have been listed for this season yet.');
      }
      return _EpisodeRow(
        key: ValueKey((tmdbId, data.seasonNumber)),
        tmdbId: tmdbId,
        season: data,
        fallbackImage: fallbackImage,
        currentEpisode: currentEpisode,
      );
    },
  );
}

class _EpisodeRow extends StatefulWidget {
  const _EpisodeRow({
    super.key,
    required this.tmdbId,
    required this.season,
    required this.fallbackImage,
    required this.currentEpisode,
  });

  final int tmdbId;
  final TmdbSeason season;
  final String? fallbackImage;
  final int? currentEpisode;

  @override
  State<_EpisodeRow> createState() => _EpisodeRowState();
}

class _EpisodeRowState extends State<_EpisodeRow> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final episodes = widget.season.episodes;
    final number = int.tryParse(_query);
    final matches = _query.isEmpty
        ? episodes
        : episodes
              .where(
                (ep) => number != null
                    ? ep.episodeNumber == number
                    : ep.name.toLowerCase().contains(_query),
              )
              .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        if (episodes.length > 6)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: PetalTextField(
              controller: _controller,
              placeholder: const Text('Find an episode by name or number'),
              textInputAction: TextInputAction.search,
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
            ),
          ),
        if (matches.isEmpty)
          const Text('No matching episodes in this season.')
        else
          MediaShelf(
            key: ValueKey(_query),
            orientation: Orientation.landscape,
            cardWidth: EpisodePortraitCard.width,
            cardHeight: EpisodePortraitCard.artworkHeight,
            captionHeight: EpisodePortraitCard.captionHeight(context),
            leadingIndex: _query.isNotEmpty
                ? 0
                : math.max(
                    0,
                    episodes.indexWhere(
                      (ep) => ep.episodeNumber == widget.currentEpisode,
                    ),
                  ),
            spacing: 16,
            padding: EdgeInsets.zero,
            itemCount: matches.length,
            itemBuilder: (context, i) => EpisodePortraitCard(
              tmdbId: widget.tmdbId,
              episode: matches[i],
              fallbackImage: widget.fallbackImage,
            ),
          ),
      ],
    );
  }
}
