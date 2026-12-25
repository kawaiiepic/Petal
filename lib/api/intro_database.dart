import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

typedef SkipRange = ({Duration start, Duration end, String label});

/// Community intro and recap times from theintrodb.org. Requests contain only
/// the show's TMDB id and the season and episode, never account details.
abstract final class IntroDatabase {
  // Separate from the backend client, so its cookies and headers are not used.
  @visibleForTesting
  static Dio dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 6),
    receiveTimeout: const Duration(seconds: 6),
    headers: {'User-Agent': 'Petal'},
  ));
  static final _cache = <String, List<SkipRange>>{};

  static Future<List<SkipRange>> episode(int show, int season, int episode) async {
    final key = '$show:$season:$episode';
    if (_cache[key] case final saved?) return saved;
    try {
      final response = await dio.get('https://api.theintrodb.org/v3/media',
        queryParameters: {'tmdb_id': show, 'season': season, 'episode': episode});
      if (_cache.length >= 100) _cache.remove(_cache.keys.first);
      return _cache[key] = parse(response.data);
    } on DioException catch (error) {
      // Unknown episodes are a normal answer; other failures may be retried.
      if (error.response?.statusCode == 404) _cache[key] = const [];
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// Credits usually have no end, so Up Next handles them instead.
  static List<SkipRange> parse(Object? data) {
    if (data is! Map) return const [];
    final ranges = <SkipRange>[];
    for (final label in const ['recap', 'intro', 'credits']) {
      final rows = data[label];
      if (rows is! List) continue;
      for (final row in rows.whereType<Map>()) {
        final start = row['start_ms'] ?? 0, end = row['end_ms'];
        if (start is! num || end is! num) continue;
        final length = end - start;
        if (start < 0 || length < 3000 || length > 600000) continue;
        ranges.add((
          start: Duration(milliseconds: start.round()),
          end: Duration(milliseconds: end.round()), label: label,
        ));
      }
    }
    return ranges;
  }
}
