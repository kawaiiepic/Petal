import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/petal_catalog.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/tmdb/tmdb.dart';

import 'support/recording_adapter.dart';

void main() {
  test(
    'Featured and all five catalog feeds work with no installed addons',
    () async {
      final paths = <Uri>[];
      TMDB.clearCache();
      final adapter = RecordingAdapter()
        ..respond = (request) {
          expect(request.path, endsWith('/tmdb/proxy'));
          final path = Uri.parse(request.queryParameters['url'] as String);
          paths.add(path);
          return jsonBody({
            'results': [
              if (path.path.startsWith('/watch/providers'))
                {
                  'provider_id': 8,
                  'provider_name': 'Netflix',
                  'logo_path': '/netflix.jpg',
                }
              else
                {
                  'id': 123,
                  'media_type': 'tv',
                  'name': 'Example',
                  'poster_path': '/poster.jpg',
                  'backdrop_path': '/hero.jpg',
                  'first_air_date': '2026-12-01',
                },
            ],
          });
        };
      BackendApi.dio = Dio()..httpClientAdapter = adapter;
      final hero = (await PetalCatalog.featured()).single;
      expect((hero.id, hero.type, hero.year), ('123', 'series', 2026));
      expect(hero.background, endsWith('/hero.jpg'));
      for (final feed in CatalogFeed.values.where(
        (feed) => feed != CatalogFeed.providers,
      )) {
        expect((await PetalCatalog.titles(feed)).single['id'], 123);
      }
      expect(
        paths.map((uri) => uri.path),
        containsAll([
          '/trending/tv/week',
          '/trending/movie/week',
          '/discover/tv',
          '/discover/movie',
        ]),
      );
      final before = paths.length;
      final provider = (await PetalCatalog.providers('CA')).single;
      expect(provider['provider_name'], 'Netflix');
      expect(provider['logo_path'], '/netflix.jpg');
      expect(paths.length, before + 1);
      expect(paths.last.path, '/watch/providers/movie');
      expect(paths.last.queryParameters, containsPair('watch_region', 'CA'));
    },
  );
}
