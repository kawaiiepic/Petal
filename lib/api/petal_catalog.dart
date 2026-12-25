import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/models/catalog_item.dart';
import 'package:petal/models/addon.dart';
import 'package:petal/models/catalog.dart';

enum CatalogFeed {
  trendingTv('catalogTrendingTv', 'Trending TV', 'tv'),
  trendingMovies('catalogTrendingMovies', 'Trending Movies', 'movie'),
  newTv('catalogNewTv', 'New TV', 'tv'),
  newMovies('catalogNewMovies', 'New Movies', 'movie'),
  providers('catalogPlatforms', 'Providers', '');

  const CatalogFeed(this.id, this.label, this.type);
  final String id, label, type;
}

class PetalCatalog {
  static final addon = Addon(
    id: 'petal.catalog',
    userId: '',
    forced: 1,
    baseUrl: 'petal://builtin',
    manifestUrl: 'petal://builtin/manifest.json',
    enabledResources: {'catalog'},
    manifest: {
      'name': 'Petal Catalog',
      'resources': ['catalog'],
      'catalogs': [
        for (final feed in CatalogFeed.values.where(
          (f) => f != CatalogFeed.providers,
        ))
          {
            'id': feed.id,
            'name': feed.label,
            'type': feed.type == 'tv' ? 'series' : 'movie',
            if (feed == CatalogFeed.trendingTv ||
                feed == CatalogFeed.trendingMovies)
              'extra': [
                {'name': 'search'},
              ],
          },
      ],
    },
  );

  static CatalogItem item(
    Map row,
    String type, {
    Map<int, String> genres = const {},
  }) {
    String art(dynamic path, String size) => path is String && path.isNotEmpty
        ? 'https://image.tmdb.org/t/p/$size$path'
        : '';
    return CatalogItem.fromJson({
      'id': row['id'].toString(),
      'name': row['title'] ?? row['name'] ?? '',
      'type': type == 'tv' ? 'series' : type,
      'poster': art(row['poster_path'], 'w342'),
      'background': art(row['backdrop_path'], 'w1280'),
      'genres': [
        for (final id in row['genre_ids'] as List? ?? [])
          if (genres[id] != null) genres[id],
      ],
      'description': row['overview'],
      'year': row['release_date'] ?? row['first_air_date'],
    });
  }

  static Future<Map<int, String>> choices(
    String type,
    bool genre,
    String region,
  ) async {
    final response = await TMDB.tmdbApi(
      genre
          ? '/genre/$type/list'
          : '/watch/providers/$type?watch_region=$region',
    );
    return {
      for (final row in response.data[genre ? 'genres' : 'results'] as List)
        row[genre ? 'id' : 'provider_id'] as int:
            row[genre ? 'name' : 'provider_name'] as String,
    };
  }

  static Future<List<CatalogItem>> catalogItems(
    Catalog catalog, {
    String? query,
  }) async {
    final feed = CatalogFeed.values.firstWhere((f) => f.id == catalog.id);
    if (query != null) {
      final rows = await _results(
        Uri(
          path: '/search/${feed.type}',
          queryParameters: {'query': query, 'include_adult': 'false'},
        ).toString(),
      );
      return [for (final row in rows) item(row, feed.type)];
    }
    final genres = choices(
      feed.type,
      true,
      '',
    ).catchError((Object _) => <int, String>{});
    final rows = await titles(feed);
    final labels = await genres;
    return [for (final row in rows) item(row, feed.type, genres: labels)];
  }

  static Future<List<Map>> _results(String path) async {
    final response = await TMDB.tmdbApi(path);
    return (response.data['results'] as List).whereType<Map>().toList();
  }

  // Only the five public Home feeds are eligible. Never persist searches,
  // addon URLs or personalized rows. Cache failures cannot break a live feed.
  static Future<List<Map>> _home(
    String key,
    Future<List<Map>> Function() fetch,
  ) async {
    final name = 'home.v1.$key';
    late List<Map> rows;
    try {
      rows = await fetch();
    } catch (error, stack) {
      try {
        final raw = (await SharedPreferences.getInstance()).getString(name);
        if (raw != null) {
          final saved = jsonDecode(raw) as Map;
          final age = DateTime.now().difference(
            DateTime.fromMillisecondsSinceEpoch(saved['time'] as int),
          );
          if (!age.isNegative && age < const Duration(days: 7))
            return (saved['rows'] as List).whereType<Map>().toList();
        }
      } catch (_) {}
      Error.throwWithStackTrace(error, stack);
    }
    _saveSnapshot(name, rows).ignore();
    return rows;
  }

  static Future<void> _saveSnapshot(String name, List<Map> rows) async {
    final prefs = await SharedPreferences.getInstance();
    const fields = [
      'id',
      'media_type',
      'name',
      'title',
      'poster_path',
      'backdrop_path',
      'overview',
      'genre_ids',
      'release_date',
      'first_air_date',
    ];
    final raw = jsonEncode({
      'time': DateTime.now().millisecondsSinceEpoch,
      'rows': [
        for (final row in rows.take(24))
          {
            for (final field in fields)
              if (row.containsKey(field)) field: row[field],
          },
      ],
    });
    if (raw.length <= 65536) await prefs.setString(name, raw);
  }

  static Future<List<Map>> titles(CatalogFeed feed) =>
      _home(feed.id, () => _titles(feed));

  static Future<List<Map>> _titles(CatalogFeed feed) async {
    if (feed == CatalogFeed.trendingTv || feed == CatalogFeed.trendingMovies) {
      return _results('/trending/${feed.type}/week');
    }
    final now = DateTime.now();
    String date(DateTime day) => day.toIso8601String().split('T').first;
    final field = feed.type == 'movie'
        ? 'primary_release_date'
        : 'first_air_date';
    return _results(
      Uri(
        path: '/discover/${feed.type}',
        queryParameters: {
          '$field.gte': date(now.subtract(const Duration(days: 30))),
          '$field.lte': date(now),
          'sort_by': '$field.desc',
          'include_adult': 'false',
        },
      ).toString(),
    );
  }

  static Future<List<Map>> providers(String region) =>
      _results('/watch/providers/movie?watch_region=$region');

  static Future<List<CatalogItem>> featured() async {
    final rows = await _home('featured', () => _results('/trending/all/week'));
    String image(dynamic path, String size) => path is String && path.isNotEmpty
        ? 'https://image.tmdb.org/t/p/$size$path'
        : '';
    return [
      for (final row in rows)
        if (row['id'] is int &&
            {'tv', 'movie'}.contains(row['media_type']) &&
            (row['backdrop_path'] != null || row['poster_path'] != null))
          CatalogItem.fromJson({
            'id': row['id'].toString(),
            'type': row['media_type'] == 'tv' ? 'series' : 'movie',
            'name': row['name'] ?? row['title'] ?? '',
            'poster': image(row['poster_path'], 'w500'),
            'background': image(row['backdrop_path'], 'w1280'),
            'description': row['overview'],
            'year': row['release_date'] ?? row['first_air_date'],
          }),
    ].take(8).toList();
  }
}
