import 'package:petal/api/stream_api.dart';
import 'package:petal/api/episode_sources.dart';
import 'package:petal/api/playback_preferences.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/models/episode.dart';
import 'package:petal/models/stream_item.dart';

abstract final class PlaybackSource {
  /// Explicit sources, including downloaded files, never perform discovery.
  static Future<StreamItem?> resolve({
    required int mediaId,
    Episode? episode,
    StreamItem? selected,
    String? profile,
    bool allowLocal = true,
    Set<String> exclude = const {},
  }) async {
    if (selected != null) return selected;
    final prefs = PlaybackPreferences.instance;
    await prefs.load();
    if (allowLocal && prefs.preferDownloads && exclude.isEmpty) {
      final local = await EpisodeSources.local(mediaId, episode);
      if (local != null) return local;
    }
    final streams = await options(
      mediaId: mediaId,
      episode: episode,
      includeExternal: exclude.isEmpty,
    );
    final List<String> titles;
    if (episode == null) {
      final movie = await TMDB.movie(mediaId);
      titles = [movie.title, movie.originalTitle];
    } else if (episode.seasonNumber == 0) {
      titles = const []; // Specials are often released under their own names.
    } else {
      final show = await TMDB.tvShow(mediaId);
      titles = [show.name, show.originalName];
    }
    return StreamApi.autoSelectStream(
      streams
          .where(
            (s) =>
                !exclude.contains(s.url) &&
                !s.isLocal &&
                (episode == null ||
                    ((s.season == null || s.season == episode.seasonNumber) &&
                        (s.episode == null ||
                            s.episode == episode.episodeNumber))),
          )
          .toList(),
      mode: prefs.sourceMode,
      titles: titles,
      preferred: episode == null
          ? const []
          : await EpisodeSources.preferred(profile, mediaId),
    );
  }

  static Future<List<StreamItem>> options({
    required int mediaId,
    Episode? episode,
    bool includeExternal = false,
  }) async {
    final imdb = episode != null
        ? (await TMDB.tvShow(mediaId)).imdbId
        : (await TMDB.movie(mediaId)).imdbId;
    if (imdb == null || imdb.isEmpty) return [];
    final streams = await StreamApi.fetchStreams(imdb, episode);
    final seen = <String>{};
    return streams
        .where(
          (source) =>
              (includeExternal || !source.external) &&
              source.url.isNotEmpty &&
              seen.add(source.url),
        )
        .toList();
  }
}
