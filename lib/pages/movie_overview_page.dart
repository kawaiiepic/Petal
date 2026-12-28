import 'package:petal/widgets/overview/title_information.dart';
import 'package:petal/widgets/overview/overview_hero.dart';
import 'package:petal/widgets/overview/overview_details.dart';
import 'package:petal/utils/taste_match.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/media/poster_card_shelf.dart';
import 'package:petal/widgets/overview/watch_activity_panel.dart';
import 'package:petal/widgets/overview/title_affinity.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/utils/watch_progress.dart';
import 'package:petal/widgets/media/media_progress_bar.dart';
import 'package:petal/models/media_card_target.dart';
import 'package:petal/widgets/connection_error_view.dart';
import 'package:petal/widgets/overview/title_comments.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/api_cache.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/router/app_router.dart';
import 'package:petal/utils/media_formatting.dart';
import 'package:petal/widgets/ios/ios_context_menu.dart';
import 'package:petal/widgets/overview/trailers_shelf.dart';
import 'package:petal/widgets/overview/overview_scaffold.dart';
import 'package:petal/widgets/overview/movie_recommendation_card.dart';
import 'package:petal/widgets/overview/overview_hero_actions.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shadcn_flutter_skeletonizer/shadcn_flutter_skeletonizer.dart';

class MovieOverviewPage extends StatefulWidget {
  final int? tmdbId;
  final String? imdbId;

  const MovieOverviewPage({super.key, this.tmdbId, this.imdbId})
    : assert(tmdbId != null || imdbId != null);

  @override
  State<MovieOverviewPage> createState() => _MovieOverviewPageState();
}

class _MovieOverviewPageState extends State<MovieOverviewPage> {
  Future<TmdbMovie>? _movie;

  final scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    initData();
  }

  @override
  void dispose() {
    scrollController.dispose();
    super.dispose();
  }

  int? _resolvedTmdbId;
  Object? _loadError;

  Future<void> initData() async {
    setState(() {
      _loadError = null;
    });
    try {
      int? tmdbId = widget.tmdbId;

      if (tmdbId == null && widget.imdbId != null) {
        final result = await ApiCache.getTmdbSearch(widget.imdbId!);

        if (result.movies.isEmpty) throw StateError('Title not found');

        tmdbId = result.movies.first.id;
      }

      if (tmdbId == null || !mounted) return;

      final movie = TMDB.movie(tmdbId);

      setState(() {
        _resolvedTmdbId = tmdbId;
        _movie = movie;
      });
    } catch (error) {
      if (mounted) setState(() => _loadError = error);
    }
  }

  double get _resumeProgress {
    final completion =
        WatchProgress.playbackCompletion(
          tmdbId: _resolvedTmdbId ?? 0,
          type: MediaType.movie,
          history: BackendCache.watchHistory.value,
          nextUp: BackendCache.continueWatching.value,
        ) ??
        0;
    return WatchProgress.isPartial(completion) ? completion : 0;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _movie,
      builder: (context, snapshot) {
        if (_loadError != null || snapshot.hasError) {
          return ConnectionErrorView(
            error: _loadError ?? snapshot.error,
            onRetry: initData,
          );
        }
        final loading = snapshot.connectionState != ConnectionState.done;
        final movie = snapshot.hasData ? snapshot.data! : null;
        final router = GoRouter.of(context);

        final cast = movie?.credits?.cast.take(12).toList();
        final director = movie?.credits?.director;
        final recommendations = movie?.recommendations?.results
            .take(15)
            .toList();

        return OverviewScaffold(
          controller: scrollController,
          loading: loading,
          hero: OverviewHero(
            type: MediaType.movie,
            id: movie?.id,
            title: movie?.title,
            backdrop: movie?.backdropPath?.isNotEmpty == true
                ? 'https://image.tmdb.org/t/p/w1280${movie!.backdropPath}'
                : null,
            logo: movie?.images?.preferredLogo?.url,
            progress: movie == null
                ? null
                : MediaProgressBar(
                    target: MediaCardTarget(
                      tmdbId: movie.id,
                      type: MediaType.movie,
                    ),
                  ),
            genres: [for (final genre in movie?.genres ?? const []) genre.name],
            synopsis: movie?.overview,
            facts: [
              if (movie != null) ...[
                  if (movie.releaseDate != null) '${movie.releaseDate!.year}',
                  if ((movie.runtime ?? 0) > 0)
                    MediaFormatting.formatRuntime(movie.runtime!),
                
                if (movie.voteAverage > 0)
                  'TMDB ${movie.voteAverage.toStringAsFixed(1)}',
              ],
            ],
            actions: OverviewHeroActions(
              mediaType: MediaType.movie,
              tmdbId: _resolvedTmdbId,
              title: movie?.title,
              play: PetalContextMenu(
                items: [
                  MenuButton(
                    trailing: const MenuShortcut(
                      activator: SingleActivator(
                        LogicalKeyboardKey.bracketLeft,
                        control: true,
                      ),
                    ),
                    onPressed: (_) {
                      if (movie != null) {
                        AppRouter.appRouter.push('/streams?movie=${movie.id}');
                      }
                    },
                    child: const Text('Select Source'),
                  ),
                ],
                child: Skeleton.keep(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([
                      BackendCache.watchHistory,
                      BackendCache.continueWatching,
                    ]),
                    builder: (context, _) => PetalButton.primary(
                      onPressed: movie != null
                          ? () => router.push(
                              '/player?media=${movie.id}&p=$_resumeProgress',
                            )
                          : null,
                      leading: const Icon(BootstrapIcons.playFill, size: 18),
                      child: Text(
                        style: TextStyle(fontSize: 16),
                        _resumeProgress > 0 ? 'Resume' : 'Play',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          children: [
            if (movie != null) ...[
              OverviewDetails(
                tagline: movie.tagline,
                director: director,
                affinity: TitleAffinity(target: TasteTitle.movie(movie)),
                onSource: () => router.push('/streams?movie=${movie.id}'),
                onDownload: () =>
                    router.push('/streams?movie=${movie.id}&download=1'),
              ),
              const SizedBox(height: 12),
              WatchActivityPanel(tmdbId: movie.id, mediaType: MediaType.movie),
            ],
            const SizedBox(height: 24),
            TrailersShelf(videos: movie?.videos?.results ?? const []),
            if (loading || (recommendations?.isNotEmpty ?? false))
              OverviewSection(
                title: 'Related',
                child: PosterCardShelf(
                  padding: EdgeInsets.zero,
                  itemCount: recommendations?.length ?? 10,
                  itemBuilder: (context, i) =>
                      MovieRecommendationCard(movie: recommendations?[i]),
                ),
              ),
            if (loading || (cast?.isNotEmpty ?? false))
              OverviewSection(
                title: 'Cast & Crew',
                child: CastShelf(cast: cast),
              ),
            if (movie != null) TitleInformation.movie(movie),
            if (_resolvedTmdbId != null) ...[
              const SizedBox(height: 8),
              CollapsibleTitleComments(
                mediaType: 'movie',
                tmdbId: _resolvedTmdbId!,
              ),
            ],
          ],
        );
      },
    );
  }
}
