import 'package:petal/models/catalog_item.dart';

/// A trailing year disambiguates remakes, but a numeric title (1917) stays intact.
class TitleSearch {
  final String title;
  final int? year;
  TitleSearch._(this.title, this.year);
  factory TitleSearch(String query) {
    final text = query.trim();
    final match = RegExp(r'^(.+?)\s+\((19\d\d|20\d\d)\)$').firstMatch(text);
    return match == null
        ? TitleSearch._(text, null)
        : TitleSearch._(match[1]!.trim(), int.parse(match[2]!));
  }
  static final _separator = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
  static String _normalize(String value) =>
      value.toLowerCase().replaceAll(_separator, ' ').trim();
  List<CatalogItem> rank(Iterable<CatalogItem> rows) {
    final query = _normalize(title);
    final buckets = List.generate(4, (_) => <CatalogItem>[]);
    final seen = <String>{};
    for (final row in rows) {
      if (row.type != 'movie' && row.type != 'series') continue;
      if (year != null && row.year != year) continue;
      if (!seen.add('${row.type}:${row.id}')) continue;
      final name = _normalize(row.name);
      final rank = name == query
          ? 0
          : name.startsWith('$query ')
          ? 1
          : name.contains(query)
          ? 2
          : 3;
      buckets[rank].add(row);
    }
    return [for (final bucket in buckets) ...bucket];
  }
}
