import 'package:flutter/foundation.dart';
import 'package:petal/api/petal_catalog.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/cache/async_cache.dart';
import 'package:petal/api/catalog_api.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/models/addon.dart';
import 'package:petal/models/catalog.dart';
import 'package:petal/models/catalog_item.dart';
import 'package:petal/models/tmdb/tmdb_search_result.dart';

class ApiCache {
  static final addonRevision = ValueNotifier<int>(0);
  static Future<List<Addon>>? _addonsFuture;
  static final _catalogItemsFuture = AsyncCache<String, List<CatalogItem>>(
    ttl: const Duration(hours: 6),
  );
  static final _tmdbSearchResult = AsyncCache<String, TmdbSearchResult>(
    ttl: const Duration(hours: 6),
  );

  static final Map<String, List<Catalog>> _catalogs = {};

  static Future<List<Addon>> getAddons() {
    _addonsFuture ??= BackendApi.fetchUserAddons();
    return _addonsFuture!;
  }

  static Future<List<Addon>> getCatalogAddons() async {
    final installed = await getAddons()
        .timeout(const Duration(seconds: 8))
        .catchError((Object _) => <Addon>[]);
    return [
      PetalCatalog.addon,
      ...installed.where((a) => a.enabledResources.contains('catalog')),
    ];
  }

  static void refreshAddons() {
    _addonsFuture = null;
    _catalogs.clear();
    _catalogItemsFuture.clear();
    CatalogApi.clearCache();
    addonRevision.value++;
  }

  static List<Catalog> getCatalogs(Addon addon) {
    return _catalogs.putIfAbsent(addon.id, () => Api.generateCatalogs(addon));
  }

  static Future<List<CatalogItem>> getCatalogItems(Catalog catalog) {
    return _catalogItemsFuture.get(
      catalog.url,
      () => CatalogApi.fetchCatalogItems(catalog),
    );
  }

  static Future<TmdbSearchResult> getTmdbSearch(String imdbId) {
    return _tmdbSearchResult.get(imdbId, () => TMDB.search(imdbId));
  }
}
