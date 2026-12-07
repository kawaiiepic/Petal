import 'dart:convert';

import 'package:petal/api/petal_catalog.dart';

import 'package:flutter/foundation.dart';

import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/exceptions/connection_exception.dart';
import 'package:petal/api/query_proxy.dart';
import 'package:petal/models/catalog.dart';
import 'package:petal/models/catalog_item.dart';

class CatalogApi {
  static final Map<Uri, List<CatalogItem>> _cache = {};

  static void clearCache() {
    _cache.clear();
  }

  static Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is String) return jsonDecode(data) as Map<String, dynamic>;
    throw const ConnectionException('Unexpected catalog response.');
  }

  static List<CatalogItem> _parseItems(dynamic payload) => [
    for (final row in (_asMap(payload)['metas'] as List? ?? const []))
      CatalogItem.fromJson(row),
  ];

  static Future<List<CatalogItem>> fetchCatalogItems(
    Catalog catalog, {
    Map<String, String>? filters,
    String? search,
  }) async {
    final url = search == null
        ? catalog.url
        : '${catalog.url.substring(0, catalog.url.length - '.json'.length)}/search=${Uri.encodeComponent(search)}.json';
    final uri = Uri.parse(url).replace(queryParameters: filters);
    if (uri.scheme == 'petal' && uri.host == 'builtin') {
      return PetalCatalog.catalogItems(catalog, query: search);
    }
    if (_cache.containsKey(uri)) {
      return _cache[uri]!;
    }

    try {
      final response = await BackendApi.dio.get(
        QueryProxy.wrap(uri.toString()),
      );

      if (response.statusCode != 200) {
        throw ConnectionException(
          'Failed to fetch catalog (${response.statusCode}).',
        );
      }

      final payload = response.data;
      final metas = payload is Map ? payload['metas'] : null;
      final large =
          metas is List && metas.length >= 100 ||
          payload is String && payload.length >= 65536;
      final items = large
          ? await compute(
              _parseItems,
              payload,
              debugLabel: 'Parse addon catalog',
            )
          : _parseItems(payload);

      if (search == null) _cache[uri] = items;
      return items;
    } on ConnectionException {
      rethrow;
    } catch (e) {
      throw ConnectionException('Could not reach ${catalog.name}.');
    }
  }
}
