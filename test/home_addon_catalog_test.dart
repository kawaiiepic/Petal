import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/api.dart';
import 'package:petal/models/addon.dart';

void main() {
  test('home accepts custom movie shelves and skips search-only catalogs', () {
    final addon = Addon(
      id: 'sample',
      userId: 'user',
      manifestUrl: 'https://example.org/manifest.json',
      baseUrl: 'https://example.org',
      forced: 0,
      manifest: {
        'catalogs': [
          {'id': 'staff-picks', 'type': 'movie'},
          {
            'id': 'search',
            'type': 'series',
            'extra': [
              {'name': 'search', 'isRequired': true},
            ],
          },
        ],
      },
    );
    final shelf = Api.generateCatalogs(addon).single;
    expect(shelf.name, 'staff-picks');
    expect(shelf.url, 'https://example.org/catalog/movie/staff-picks.json');
  });
}
