import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/home_layout.dart';
import 'package:petal/api/petal_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final feeds = CatalogFeed.values.map((feed) => feed.id).toList();

  test('default Petal Catalog shelves sit above friends and the calendar', () {
    final layout = HomeLayout();
    final friends = layout.order.indexOf('friends');
    expect(layout.order.sublist(friends - feeds.length, friends), feeds);
    expect(layout.order[friends + 1], 'calendar');
  });

  test(
    'older layouts move late and newly added Petal feeds above both sections',
    () async {
      SharedPreferences.setMockInitialValues({
        'home.layout': jsonEncode({
          'order': [
            'downloads',
            'calendar',
            feeds.first,
            'friends',
            'watchlist',
          ],
          'hidden': [feeds.first],
        }),
      });
      final layout = HomeLayout();
      await layout.load();
      expect(layout.order.take(feeds.length + 4), [
        'downloads',
        ...feeds,
        'calendar',
        'friends',
        'watchlist',
      ]);
      expect(layout.hidden, {feeds.first});

      await layout.move('calendar', -1);
      final reloaded = HomeLayout();
      await reloaded.load();
      expect(reloaded.order, layout.order);
    },
  );
}
