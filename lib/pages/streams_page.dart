import 'package:petal/navigation/tv_layout.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/widgets/ios/petal_status.dart';
import 'package:petal/widgets/ios/petal_filters.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/api/stream_api.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/models/episode.dart';
import 'package:petal/models/stream_item.dart';
import 'package:petal/models/tmdb/tmdb_episode.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/widgets/media/media_artwork.dart';
import 'package:petal/widgets/streams/stream_tile.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class StreamsPage extends StatefulWidget {
  final int? showId;
  final int? movieId;
  final Episode? episode;
  final bool download;

  const StreamsPage({
    super.key,
    this.showId,
    this.movieId,
    this.episode,
    this.download = false,
  });

  @override
  State<StreamsPage> createState() => _StreamsPageState();
}

class _StreamsPageState extends State<StreamsPage> {
  late Future<
    ({String title, String? subtitle, String? artwork, String? imdbId})
  >
  _metadata;
  late Future<SourceResults> _streams;
  String? _selectedAddon;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(covariant StreamsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.download != widget.download) _selectedAddon = null;
    if (oldWidget.showId != widget.showId ||
        oldWidget.movieId != widget.movieId ||
        oldWidget.episode?.seasonNumber != widget.episode?.seasonNumber ||
        oldWidget.episode?.episodeNumber != widget.episode?.episodeNumber) {
      _selectedAddon = null;
      _reload();
    }
  }

  void _reload() {
    final showId = widget.showId,
        movieId = widget.movieId,
        episode = widget.episode;
    _metadata = _loadMetadata(showId, movieId, episode);
    _streams = _metadata.then((data) {
      if (data.imdbId == null || data.imdbId!.isEmpty) {
        return (providers: 0, failed: 0, streams: <StreamItem>[]);
      }
      return StreamApi.discover(data.imdbId!, episode);
    });
  }

  Future<({String title, String? subtitle, String? artwork, String? imdbId})>
  _loadMetadata(int? showId, int? movieId, Episode? episode) async {
    if (showId != null && episode != null) {
      final details = await Future.wait([
        TMDB.tvShow(showId),
        TMDB.tvEpisode(showId, episode.seasonNumber, episode.episodeNumber),
      ]);
      final show = details[0] as TmdbShow;
      final ep = details[1] as TmdbEpisode;
      return (
        title: show.name,
        subtitle: ep.name,
        artwork: ep.stillUrl ?? show.backdropUrl,
        imdbId: show.imdbId,
      );
    }
    if (movieId == null) throw StateError('Missing media identifier');
    final TmdbMovie movie = await TMDB.movie(movieId);
    return (
      title: movie.title,
      subtitle: null,
      artwork: movie.backdropPath == null
          ? null
          : 'https://image.tmdb.org/t/p/w780${movie.backdropPath}',
      imdbId: movie.imdbId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final episodeLabel = widget.episode == null
        ? null
        : 'S${widget.episode!.seasonNumber} · E${widget.episode!.episodeNumber}';
    return FutureBuilder(
      future: _metadata,
      builder: (context, metadata) {
        final data = metadata.data;
        return FutureBuilder<SourceResults>(
          future: _streams,
          builder: (context, snapshot) {
            final loading = snapshot.connectionState != ConnectionState.done;
            final result = loading ? null : snapshot.data;
            final sources = result?.streams ?? const <StreamItem>[];
            final allStreams = widget.download
                ? sources
                      .where(
                        (s) => !s.external && DownloadManager.canSave(s.url),
                      )
                      .toList()
                : sources;
            final addons = <String, String>{
              for (final stream in allStreams)
                stream.addon.id: stream.providerName,
            };
            final selected = addons.containsKey(_selectedAddon)
                ? _selectedAddon
                : null;
            final streams = selected == null
                ? allStreams
                : allStreams
                      .where((stream) => stream.addon.id == selected)
                      .toList();
            final missingId = data != null && (data.imdbId?.isEmpty ?? true);
            final unavailable = snapshot.hasError || (result?.failed ?? 0) > 0;
            return CustomScrollView(
              shrinkWrap: true,
              primary: false,
              physics: const ClampingScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      TvLayout.isCompact(context) ? 8 : 20,
                      20,
                      16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            widget.download
                                ? 'Choose a download'
                                : 'Select source',
                            style: const TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -.4,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            if (data?.artwork?.isNotEmpty == true ||
                                (!metadata.hasData && !metadata.hasError)) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: SizedBox(
                                  width: 112,
                                  height: 63,
                                  child: MediaArtwork(
                                    imageUrl: data?.artwork,
                                    fallback: Center(
                                      child: Icon(
                                        LucideIcons.film,
                                        color: colors.primary,
                                      ),
                                    ),
                                    isLoading:
                                        !metadata.hasData && !metadata.hasError,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    data?.title ??
                                        (metadata.hasError
                                            ? (episodeLabel == null
                                                  ? 'Movie'
                                                  : 'Episode')
                                            : 'Loading title'),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (episodeLabel != null)
                                    Text(
                                      [
                                        episodeLabel,
                                        if (data?.subtitle?.isNotEmpty == true)
                                          data!.subtitle!,
                                      ].join(' · '),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: colors.mutedForeground,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (addons.length > 1) ...[
                          const SizedBox(height: 16),
                          PetalFilters<String?>(
                            options: {null: 'All', ...addons},
                            pinFirst: true,
                            value: selected,
                            onChanged: (id) =>
                                setState(() => _selectedAddon = id),
                          ),
                        ],
                        if (streams.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Text(
                            '${streams.length}${selected == null ? '' : ' of ${allStreams.length}'} ${allStreams.length == 1 ? 'source' : 'sources'}${unavailable ? ' · Some add-ons didn’t respond' : ''}',
                            style: TextStyle(
                              fontSize: 14,
                              color: colors.mutedForeground,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (loading)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: PetalActivityIndicator()),
                    ),
                  )
                else if (snapshot.hasError || streams.isEmpty)
                  SliverToBoxAdapter(
                    child: PetalStatus(
                      icon: widget.download
                          ? LucideIcons.download
                          : LucideIcons.server,
                      title: missingId
                          ? 'Title ID unavailable'
                          : unavailable
                          ? 'Couldn’t load sources'
                          : result?.providers == 0
                          ? 'No streaming add-ons'
                          : widget.download
                          ? 'No downloads available'
                          : 'No sources found',
                      message: missingId
                          ? 'Petal needs an IMDb ID to look up sources for this title.'
                          : unavailable
                          ? 'Check your connection and try again.'
                          : result?.providers == 0
                          ? 'Enable a streaming add-on to find sources.'
                          : widget.download && sources.isNotEmpty
                          ? 'These sources only support playback.'
                          : 'Your installed add-ons returned no sources for this title.',
                      action: missingId
                          ? null
                          : result?.providers == 0
                          ? PetalButton.primary(
                              onPressed: () => context.go('/addons'),
                              child: const Text('Manage add-ons'),
                            )
                          : PetalButton.secondary(
                              onPressed: () => setState(_reload),
                              child: const Text('Try again'),
                            ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: StreamTile(
                            stream: streams[index],
                            tmdbId: widget.showId ?? widget.movieId!,
                            episode: widget.episode,
                            download: widget.download,
                            mediaTitle: data?.title,
                            episodeTitle: data?.subtitle,
                            title:
                                episodeLabel ??
                                data?.title ??
                                streams[index].title,
                          ),
                        ),
                        childCount: streams.length,
                      ),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 16)),
              ],
            );
          },
        );
      },
    );
  }
}
