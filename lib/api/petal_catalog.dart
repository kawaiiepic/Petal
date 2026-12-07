import 'dart:math';

import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/models/catalog_item.dart';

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
  static Future<List<Map>> _results(String path) async {
    final response = await TMDB.tmdbApi(path);
    return (response.data['results'] as List).whereType<Map>().toList();
  }

  static Future<List<Map>> titles(CatalogFeed feed) async {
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

  static Future<List<Map>> providers(String region) async {
    final providers = await _results(
      '/watch/providers/movie?watch_region=$region',
    );
    final random = Random();
    Object? lastError;
    final cards = await Future.wait(
      providers.take(12).map((provider) async {
        final first = random.nextBool() ? 'movie' : 'tv';
        for (final type in [first, first == 'movie' ? 'tv' : 'movie']) {
          final path = Uri(
            path: '/discover/$type',
            queryParameters: {
              'watch_region': region,
              'with_watch_providers': '${provider['provider_id']}',
              'include_adult': 'false',
            },
          );
          List<Map> results;
          try {
            results = await _results(path.toString());
          } catch (error) {
            lastError = error;
            continue;
          }
          final titles = results
              .where(
                (item) => (item['poster_path'] as String?)?.isNotEmpty == true,
              )
              .toList();
          if (titles.isNotEmpty) {
            return {
              ...provider,
              'poster_path':
                  titles[random.nextInt(titles.length)]['poster_path'],
              'type': type,
            };
          }
        }
        return null;
      }),
    );
    final available = cards.whereType<Map>().toList();
    if (available.isEmpty && lastError != null) throw lastError!;
    return available;
  }

  static Future<List<CatalogItem>> featured() async {
    final rows = await _results('/trending/all/week');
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
