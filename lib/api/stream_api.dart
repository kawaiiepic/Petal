import 'dart:convert';
import 'package:petal/api/catalog_api.dart';

import 'package:petal/api/api_cache.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/exceptions/connection_exception.dart';
import 'package:petal/api/query_proxy.dart';
import 'package:petal/models/addon.dart';
import 'package:petal/models/catalog.dart';
import 'package:petal/models/catalog_item.dart';
import 'package:petal/models/episode.dart';
import 'package:petal/models/stream_item.dart';
import 'package:petal/api/episode_sources.dart';
import 'package:petal/api/playback_preferences.dart';

typedef SourceResults = ({List<StreamItem> streams, int providers, int failed});

class StreamApi {
  static Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is String) return jsonDecode(data) as Map<String, dynamic>;
    return <String, dynamic>{};
  }

  static Future<List<StreamItem>> fetchStreams(
    String imdbId,
    Episode? episode,
  ) async => (await discover(imdbId, episode)).streams;

  static Future<SourceResults> discover(String imdbId, Episode? episode) async {
    final addons = (await ApiCache.getAddons())
        .where((a) => a.enabledResources.contains('stream')).toList();
    final type = episode != null ? 'series' : 'movie';
    final id = episode != null
        ? '$imdbId:${episode.seasonNumber}:${episode.episodeNumber}'
        : imdbId;
    final results = await Future.wait(
      addons.map((addon) => _fetchFromAddon(addon, type, id)),
    );
    return (
      providers: addons.length,
      failed: results.where((result) => result == null).length,
      streams: [for (final result in results) ...?result],
    );
  }

  // A failed request is distinct from a provider returning no matches.
  static Future<List<StreamItem>?> _fetchFromAddon(
    Addon addon, String type, String id,
  ) async {
    try {
      final url = '${addon.baseUrl}/stream/$type/$id.json';
      final res = await BackendApi.dio.get(QueryProxy.wrap(url));
      if (res.statusCode != 200) return null;
      final rows = _asMap(res.data)['streams'];
      if (rows is! List) return null;
      final streams = <StreamItem>[];
      for (final row in rows.whereType<Map<String, dynamic>>()) {
        final url = row['url'] ?? row['externalUrl'];
        if (url is! String || url.trim().isEmpty) continue;
        if ((row['name'] ?? '') is! String ||
            (row['title'] ?? row['description'] ?? '') is! String) continue;
        streams.add(StreamItem.fromJson(row, addon));
      }
      return streams;
    } catch (_) {
      return null;
    }
  }

  static StreamItem? streamFromUrl(List<StreamItem> streams, String url) {
    if (streams.isEmpty) return null;

    return streams.firstWhere((s) {
      if (s.url == url) return true;
      return false;
    });
  }

  static StreamItem? autoSelectStream(List<StreamItem> streams, {SourceMode mode = SourceMode.automatic, List<String> preferred = const [], List<String> titles = const []}) {
    final wanted = titles.map(_normalize).where((t) => t.isNotEmpty).toList();
    StreamItem? best;
    var high = 0;
    for (final stream in streams) {
      var score = _score(stream, mode, preferred);
      // Outweigh quality and remembered-source bonuses, but keep a last resort.
      if (wanted.isNotEmpty) {
        final label = ' ${_normalize('${stream.name} ${stream.title}')} ';
        if (!wanted.any((title) => label.contains(' $title '))) score -= 2000;
        final file = ' ${_normalize(stream.fileLabel)} ';
        if (_extras.hasMatch(file) &&
            !wanted.any((title) => _extras.hasMatch(' $title '))) score -= 2000;
      }
      if (best == null || score > high) { best = stream; high = score; }
    }
    return best;
  }

  static final _extras = RegExp(
    r' (specials|previews?|documentary|ncop|nced|creditless|trailer) ',
  );

  static String _normalize(String text) => text
      .toLowerCase()
      .replaceAll(RegExp("['’`]"), '')
      .replaceAll('&', ' and ')
      .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ')
      .trim();

  static int _score(StreamItem s, SourceMode mode, List<String> preferred) {
    int score = 0;

    final name = '${s.name} ${s.title}'.toUpperCase();

    if (name.contains('2160P') || name.contains('4K')) {
      score += 40;
    } else if (name.contains('1080P'))
      score += 30;
    else if (name.contains('720P'))
      score += 20;
    else if (name.contains('480P'))
      score += 10;

    if (mode == SourceMode.best) score *= 12;
    if (mode == SourceMode.saver) score = score == 0 ? 0 : (50 - score) * 12;
    if (preferred.isNotEmpty) {
      final labels = EpisodeSources.fingerprint(s);
      if (labels.first == preferred.first) score += 24;
      for (final label in labels.skip(1)) {
        if (preferred.contains(label)) score += label.startsWith('group:') ? 18 : 3;
      }
    }
    if (name.contains('BLURAY') || name.contains('BLU-RAY')) {
      score += 15;
    } else if (name.contains('WEB-DL') || name.contains('WEBDL'))
      score += 12;
    else if (name.contains('WEBRIP'))
      score += 10;
    else if (name.contains('HDRIP'))
      score += 8;

    if (name.contains("WEB")) score += 20;

    if (name.contains('HDR') || name.contains('DOLBY')) score += 5;

    if (name.contains('CAM') || name.contains('.TS')) score -= 30;

    if (name.contains('⚡')) score += 30;

    if (s.external) score -= 1000;

    return score;
  }

  static Future<List<CatalogItem>> searchCatalogItems(
    String query,
    List<Addon> addons,
  ) async {
    final List<CatalogItem> allItems = [];
    var attempted = 0;
    var failed = 0;

    for (final addon in addons) {
      if (!addon.enabledResources.contains('catalog')) continue;

      final List<Catalog> catalogs =
          (addon.manifest?["catalogs"] as List<dynamic>?)
              ?.map((c) => Catalog.fromJson(c as Map<String, dynamic>))
              .toList() ??
          [];

      for (final Catalog catalog in catalogs) {
        final supportsSearch = catalog.extra.any((e) => e.name == 'search');
        if (!supportsSearch) continue;

        attempted++;
        try {
          final source = Catalog(id: catalog.id, name: catalog.name, type: catalog.type,
            url: '${addon.baseUrl}/catalog/${catalog.type}/${catalog.id}.json');
          allItems.addAll(await CatalogApi.fetchCatalogItems(source, search: query));
        } catch (e) {
          failed++;
          print('Search request failed: $e');
        }
      }
    }

    if (allItems.isEmpty && attempted > 0 && failed == attempted) {
      throw const ConnectionException('Could not reach any catalog addon.');
    }

    return allItems;
  }

  static Future<CatalogItem?> fetchCatalogItemById(
    String id,
    String type, {
    required String baseUrl,
  }) async {
    final url = '$baseUrl/$type/$id.json';
    try {
      final res = await BackendApi.dio.get(QueryProxy.wrap(url));
      if (res.statusCode != 200) return null;
      final data = _asMap(res.data);
      return CatalogItem.fromJson(data['meta']);
    } catch (e) {
      print('Error fetching CatalogItem $id: $e');
      throw ConnectionException('Could not load this title.');
    }
  }

  static Future<CatalogItem?> fetchCatalogItem(
    CatalogItem item, {
    required String baseUrl,
  }) async {
    return fetchCatalogItemById(item.id, item.type, baseUrl: baseUrl);
  }
}
