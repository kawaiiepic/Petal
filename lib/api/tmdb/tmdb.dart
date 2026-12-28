import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/cache/async_cache.dart';
import 'package:petal/api/tmdb/metadata_request_queue.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/images.dart';
import 'package:petal/models/tmdb/tmdb_images.dart';
import 'package:petal/models/tmdb/media_platform.dart';
import 'package:petal/models/tmdb/tmdb_episode.dart';
import 'package:petal/models/tmdb/tmdb_image_urls.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_person.dart';
import 'package:petal/models/tmdb/tmdb_search_result.dart';
import 'package:petal/models/tmdb/tmdb_season.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';

class TMDB {
  static Map<String, Future<Uint8List>> imageData = {};
  static const apiUrl = 'api.themoviedb.org';
  static const imageUrl = TmdbImageUrls.poster;

  static final Map<String, Future<String>> _episodeStillCache = {};
  static final _requests = AsyncCache<String, Response>(
    ttl: const Duration(hours: 6),
  );

  static final _queue = MetadataRequestQueue();

  static Future<Response> tmdbApi(String path, {bool decoration = false}) => _requests.get(
    path,
    () async {
      final response = await _queue.read(() => BackendApi.dio.get(
        '${Api.ServerUrl}/tmdb/proxy',
        queryParameters: {'url': path},
        options: Options(receiveTimeout: const Duration(seconds: 35)),
      ), decoration: decoration);
      return response;
    },
    ttlFor: (response) => response.headers.value('X-Petal-Partial-Metadata') == '1'
        ? const Duration(minutes: 2) : const Duration(hours: 6),
  );

  static void clearCache() {
    _requests.clear();
    _episodeStillCache.clear();
    imageData.clear();
  }

  static Future<String?> titleLogo(int tmdbId, MediaType type) async =>
      (await _images(tmdbId, type))?.preferredLogo?.url;

  /// Shares its request with [titleLogo].
  static Future<String?> titledBackdrop(int tmdbId, MediaType type) async =>
      (await _images(tmdbId, type))?.titledBackdrop?.url;

  static Future<TmdbImages?> _images(int tmdbId, MediaType type) async {
    final path = '/${type == MediaType.movie ? 'movie' : 'tv'}/$tmdbId';
    // Reuse details if available, but don't request credits, recommendations
    // and videos merely to decorate a thumbnail.
    if (_requests.peek('$path$_details') != null) {
      return type == MediaType.movie
          ? (await movie(tmdbId)).images
          : (await tvShow(tmdbId)).images;
    }
    final response = await tmdbApi('$path/images?include_image_language=en,null', decoration: true);
    final data = response.data;
    if (data is! Map) return null;
    return TmdbImages.fromJson({
      'logos': data['logos'],
      'backdrops': data['backdrops'],
    });
  }

  /// Prefer the original network for TV. For other titles, only show a
  /// subscription service when TMDB lists one in the selected region.
  static Future<MediaPlatform?> mediaPlatform(
    int tmdbId,
    MediaType type, {
    String? region,
  }) async {
    final country = region?.toUpperCase();
    final hasRegion =
        country != null && RegExp(r'^[A-Z]{2}$').hasMatch(country);
    if (type == MediaType.show) {
      final existing = _requests.peek('/tv/$tmdbId') ?? _requests.peek('/tv/$tmdbId$_details');
      if (existing != null) {
        final data = (await existing).data;
        final network = data is Map ? _platformWithLogo(data['networks'], original: true) : null;
        if (network != null || !hasRegion) return network;
      }
      final suffix = hasRegion ? '?append_to_response=watch/providers' : '';
      final data = (await tmdbApi('/tv/$tmdbId$suffix', decoration: true)).data;
      if (data is! Map) return null;
      return _platformWithLogo(data['networks'], original: true) ??
          (hasRegion
              ? _regionalPlatform(data['watch/providers'], country)
              : null);
    }
    if (!hasRegion) return null;
    final data = (await tmdbApi('/movie/$tmdbId/watch/providers', decoration: true)).data;
    return _regionalPlatform(data, country);
  }

  static MediaPlatform? _regionalPlatform(Object? data, String country) {
    if (data is! Map || data['results'] is! Map) return null;
    final entry = (data['results'] as Map)[country];
    return entry is Map
        ? _platformWithLogo(entry['flatrate'], original: false)
        : null;
  }

  static MediaPlatform? _platformWithLogo(
    Object? data, {
    required bool original,
  }) {
    if (data is! List) return null;
    for (final entry in data) {
      if (entry is! Map) continue;
      final name = entry[original ? 'name' : 'provider_name'];
      final path = entry['logo_path'];
      if (name is String &&
          name.trim().isNotEmpty &&
          path is String &&
          path.startsWith('/') &&
          path.length > 1) {
        return MediaPlatform(
          name: name.trim(),
          logoUrl: 'https://image.tmdb.org/t/p/w92$path',
          isOriginalNetwork: original,
        );
      }
    }
    return null;
  }

  // Cache functions

  static Future<String> episodeStill(String tmdb, int season, int episode) {
    final key = '$tmdb:$season:$episode';

    return _episodeStillCache.putIfAbsent(key, () async {
      try {
        return await _fetchEpisodeStill(tmdb, season, episode);
      } catch (e) {
        _episodeStillCache.remove(key);
        rethrow;
      }
    });
  }

  // Store the parsed model with its response so both expire together, including
  // the shorter TTL for partial metadata. Callers must treat models as read-only.
  static Future<T> _model<T>(
    String path,
    T Function(Map<String, dynamic>) decode,
  ) async {
    final response = await tmdbApi(path);
    if (response.statusCode != 200) throw Exception('Metadata lookup failed');
    return response.extra.putIfAbsent('petal.model', () => decode(response.data)) as T;
  }

  static const _details = '?append_to_response=images,external_ids,videos,credits,recommendations&include_image_language=en,null';

  static Future<TmdbSearchResult> search(String searchedId) => _model(
    '/find/$searchedId?external_source=imdb_id',
    TmdbSearchResult.fromJson,
  );

  static Future<TmdbEpisode> tvEpisode(
    int tmdbId,
    int seasonNumber,
    int episodeNumber,
  ) => _model(
    '/tv/$tmdbId/season/$seasonNumber/episode/$episodeNumber?append_to_response=images',
    TmdbEpisode.fromJson,
  );

  static Future<TmdbSeason> tvSeason(int tmdbId, int seasonNumber) =>
      _model('/tv/$tmdbId/season/$seasonNumber', TmdbSeason.fromJson);

  static Future<TmdbShow> tvShow(int tmdbId) async {
    if (tmdbId <= 0) throw ArgumentError.value(tmdbId, 'tmdbId');
    return _model('/tv/$tmdbId$_details', TmdbShow.fromJson);
  }

  static Future<TmdbMovie> movie(int tmdbId) =>
      _model('/movie/$tmdbId$_details', TmdbMovie.fromJson);

  static Future<TmdbPerson> person(int id) => _model(
    '/person/$id?append_to_response=combined_credits,external_ids',
    TmdbPerson.fromJson,
  );

  static Future<String> _fetchEpisodeStill(
    String tmdb,
    int season,
    int episode,
  ) async {
    final response = await tmdbApi(
      '/tv/$tmdb/season/$season/episode/$episode/images',
    );

    if (response.statusCode != 200) throw Exception('Episode Still failed');

    final images = Images.fromJson(response.data);
    if (images.stills == null || images.stills!.isEmpty)
      return Future.error(Exception('No stills'));

    print(
      "Getting this image: ${'https://image.tmdb.org/t/p/original${images.stills![0].filePath!}'}",
    );

    // w780 is ideal for episode stills — good quality without being huge

    return 'https://image.tmdb.org/t/p/original${images.stills![0].filePath!}';
  }

  static Future<String> poster(MediaType mediaType, String tmdb) async {
    final path = mediaType == MediaType.show
        ? '/tv/$tmdb/images'
        : '/movie/$tmdb/images';
    final response = await tmdbApi(path);

    if (response.statusCode != 200) throw Exception('Episode Still failed');

    final images = Images.fromJson(response.data);
    if (images.posters == null || images.posters!.isEmpty)
      return Future.error(Exception('No posters'));

    print(
      "Getting this image: ${'https://image.tmdb.org/t/p/original${images.posters![0].filePath!}'}",
    );

    // w780 is ideal for episode stills — good quality without being huge

    return 'https://image.tmdb.org/t/p/original${images.posters![0].filePath!}';
  }

  // Old Functions...

  // static Future<String> posterUrl(MediaType mediaType, String tmdb) async {
  //   Uri url = Uri();
  //   if (mediaType == MediaType.show) {
  //     url = Uri.https('api.themoviedb.org', '/3/tv/$tmdb/images', {'language': 'en'});
  //   } else if (mediaType == MediaType.movie) {
  //     url = Uri.https('api.themoviedb.org', '/3/movie/$tmdb/images', {'language': 'en'});
  //   }

  //   var response = await http.get(url, headers: _headers);

  //   if (response.statusCode == 200) {
  //     var images = Images.fromJson(jsonDecode(response.body));

  //     if (images.posters != null && images.posters!.isNotEmpty) {
  //       return 'https://image.tmdb.org/t/p/original${images.posters![0].filePath!}';
  //     } else {
  //       throw Exception();
  //     }
  //   } else {
  //     throw Future.error(Exception);
  //   }
  // }

  // static Future<Uint8List> _poster(MediaType mediaType, String tmdb) async {
  //   File? file;
  //   if (kIsWeb) {
  //   } else {
  //     final directory = await getApplicationCacheDirectory();
  //     file = File('${directory.path}/cache/tmdb/poster_$tmdb.jpg');

  //     // check disk cache first
  //     if (await file.exists()) {
  //       final bytes = await file.readAsBytes();
  //       return bytes;
  //     }
  //   }

  //   final path = mediaType == MediaType.show ? '/3/tv/$tmdb/images' : '/3/movie/$tmdb/images';
  //   final url = Uri.https('api.themoviedb.org', path, {'language': 'en'});

  //   final response = await http.get(url, headers: _headers);
  //   if (response.statusCode != 200) return Future.error(Exception('Failed: ${response.statusCode}'));

  //   final images = Images.fromJson(jsonDecode(response.body));
  //   if (images.posters == null || images.posters!.isEmpty) return Future.error(Exception('No posters'));

  //   final art = await http.get(Uri.parse(Api.proxyImage('https://image.tmdb.org/t/p/w500${images.posters![0].filePath!}')));
  //   // use w500 instead of original — much smaller file, plenty for a poster thumbnail

  //   if (!kIsWeb && file != null) {
  //     await file.create(recursive: true); // use async version
  //     await file.writeAsBytes(art.bodyBytes);
  //   }

  //   return art.bodyBytes;
  // }

  // static Future<Uint8List> _movieBackdrop(String tmdbId) async {
  //   File? file;

  //   if (kIsWeb) {
  //   } else {
  //     final directory = await getApplicationCacheDirectory();
  //     file = File('${directory.path}/cache/tmdb/backdrop_$tmdbId.jpg');

  //     if (await file.exists()) {
  //       return await file.readAsBytes();
  //     }
  //   }

  //   final url = Uri.https('api.themoviedb.org', '/3/movie/$tmdbId/images');
  //   final response = await http.get(url, headers: _headers);

  //   if (response.statusCode != 200) return Future.error(Exception('Failed: ${response.statusCode}'));

  //   final images = Images.fromJson(jsonDecode(response.body));
  //   if (images.backdrops == null || images.backdrops!.isEmpty) return Future.error(Exception('No Backdrops'));

  //   print("Getting this image: ${'https://image.tmdb.org/t/p/original${images.backdrops![0].filePath!}'}");

  //   final art = await http.get(Uri.parse(Api.proxyImage('https://image.tmdb.org/t/p/original${images.backdrops![0].filePath!}')));
  //   // w780 is ideal for episode stills — good quality without being huge

  //   if (!kIsWeb && file != null) {
  //     await file.create(recursive: true);
  //     await file.writeAsBytes(art.bodyBytes);
  //   }

  //   return art.bodyBytes;
  // }

  // static Future<String> episode_still(String tmdb, int season, int episode) async {
  //   File? file;
  //   if (kIsWeb) {
  //   } else {
  //     final directory = await getApplicationCacheDirectory();
  //     file = File('${directory.path}/cache/tmdb/still_${season}_${episode}_$tmdb.txt');

  //     if (await file.exists()) {
  //       return await file.readAsString();
  //     }
  //   }

  //   final url = Uri.https('api.themoviedb.org', '/3/tv/$tmdb/season/$season/episode/$episode/images');
  //   final response = await http.get(url, headers: _headers);

  //   if (response.statusCode != 200) return Future.error(Exception('Failed: ${response.statusCode}'));

  //   print("Images array: ${response.body}");

  //   final images = Images.fromJson(jsonDecode(response.body));
  //   if (images.stills == null || images.stills!.isEmpty) return Future.error(Exception('No stills'));

  //   print("Getting this image: ${'https://image.tmdb.org/t/p/original${images.stills![0].filePath!}'}");

  //   // w780 is ideal for episode stills — good quality without being huge

  //   if (!kIsWeb && file != null) {
  //     await file.create(recursive: true);
  //     await file.writeAsString('https://image.tmdb.org/t/p/original${images.stills![0].filePath!}');
  //   }

  //   return 'https://image.tmdb.org/t/p/original${images.stills![0].filePath!}';
  // }

  // static Future<Uint8List> _episode_still(String tmdb, int season, int episode) async {
  //   File? file;
  //   if (kIsWeb) {
  //   } else {
  //     final directory = await getApplicationCacheDirectory();
  //     file = File('${directory.path}/cache/tmdb/still_${season}_${episode}_$tmdb.jpg');

  //     if (await file.exists()) {
  //       return await file.readAsBytes();
  //     }
  //   }

  //   final url = Uri.https('api.themoviedb.org', '/3/tv/$tmdb/season/$season/episode/$episode/images');
  //   final response = await http.get(url, headers: _headers);

  //   if (response.statusCode != 200) return Future.error(Exception('Failed: ${response.statusCode}'));

  //   print("Images array: ${response.body}");

  //   final images = Images.fromJson(jsonDecode(response.body));
  //   if (images.stills == null || images.stills!.isEmpty) return Future.error(Exception('No stills'));

  //   print("Getting this image: ${'https://image.tmdb.org/t/p/original${images.stills![0].filePath!}'}");

  //   final art = await http.get(Uri.parse(Api.proxyImage('https://image.tmdb.org/t/p/original${images.stills![0].filePath!}')));
  //   // w780 is ideal for episode stills — good quality without being huge

  //   if (!kIsWeb && file != null) {
  //     await file.create(recursive: true);
  //     await file.writeAsBytes(art.bodyBytes);
  //   }

  //   return art.bodyBytes;
  // }
}
