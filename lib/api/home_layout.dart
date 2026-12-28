import 'dart:convert';

import 'package:petal/api/petal_catalog.dart';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomeLayout extends ChangeNotifier {
  static final instance = HomeLayout();
  static const _orderVersion = 1;
  static final labels = <String, String>{
    'surprise': 'Surprise me',
    'stats': 'Statistics',
    'upcoming': 'Upcoming',
    'deck': 'Continue Watching',
    'start': 'Start now',
    'watchlist': 'Watchlist',
    'liked': 'Liked',
    'recent': 'Recently watched',
    'stalled': 'Stalled',
    'rewatched': 'Most rewatched',
    'because': 'Because you watched',
    'catalogs': 'Add-on catalogs',
    'downloads': 'Downloads',
    for (final feed in CatalogFeed.values) feed.id: feed.label,
    'friends': 'Friends',
    'calendar': 'Release calendar',
  };
  List<String> order = labels.keys.toList();
  Set<String> hidden = {'start'};
  bool _loaded = false;
  int _revision = 0;
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  Future<void> load() {
    if (_loaded) return Future.value();
    return _loading ??= () async {
      final revision = _revision;
      try {
        final raw = (await SharedPreferences.getInstance()).getString(
          'home.layout',
        );
        if (raw != null && revision == _revision) {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          Iterable<String> migrate(List values) sync* {
            for (final id in values.whereType<String>()) {
              if (id == 'catalogNew') {
                yield CatalogFeed.newTv.id;
                yield CatalogFeed.newMovies.id;
              } else if (labels.containsKey(id)) {
                yield id;
              }
            }
          }

          final savedOrder = {
            ...migrate(map['order'] as List),
            ...labels.keys,
          }.toList();
          if (map['orderVersion'] != _orderVersion) {
            // Older layouts could append newly added Petal feeds after the calendar.
            final anchor = savedOrder.indexWhere(
              (id) => id == 'friends' || id == 'calendar',
            );
            final feedIds = CatalogFeed.values.map((feed) => feed.id).toSet();
            final lateFeeds = savedOrder
                .skip(anchor)
                .where(feedIds.contains)
                .toList();
            savedOrder.removeWhere(lateFeeds.contains);
            savedOrder.insertAll(anchor, lateFeeds);
          }
          order = savedOrder;
          hidden = migrate(map['hidden'] as List).toSet();
        }
      } catch (_) {}
      _loaded = true;
      notifyListeners();
    }();
  }

  Future<void> setVisible(String id, bool visible) {
    if (visible) {
      hidden.remove(id);
    } else {
      hidden.add(id);
    }
    return _save();
  }

  static const pinned = ['surprise', 'deck'];
  List<String> get movable =>
      order.where((id) => !pinned.contains(id)).toList();

  Future<void> move(String id, int delta) {
    final index = movable.indexOf(id);
    return reorder(index, index + delta);
  }

  // Drag indices refer only to the editable rows. Keep pinned slots intact
  // when saving, including for existing layouts with interleaved pins.
  Future<void> reorder(int from, int to) {
    final sections = movable;
    if (from == to ||
        from < 0 ||
        from >= sections.length ||
        to < 0 ||
        to >= sections.length)
      return Future.value();
    sections.insert(to, sections.removeAt(from));
    var index = 0;
    order = [
      for (final id in order) pinned.contains(id) ? id : sections[index++],
    ];
    return _save();
  }

  Future<void> reset() {
    order = labels.keys.toList();
    hidden = {'start'};
    return _save();
  }

  Future<void> _save() {
    _revision++;
    _loaded = true;
    notifyListeners();
    final raw = jsonEncode({
      'orderVersion': _orderVersion,
      'order': order,
      'hidden': hidden.toList(),
    });
    return _writes = _writes.catchError((Object _) {}).then((_) async {
      await (await SharedPreferences.getInstance()).setString(
        'home.layout',
        raw,
      );
    });
  }
}
