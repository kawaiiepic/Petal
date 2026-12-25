import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

typedef ReleaseCheck = ({DateTime checked, DateTime? next, DateTime? last, bool ended});

/// Remembers when each followed title needs checking, so a large library can be
/// covered in small batches instead of only ever checking its first titles.
/// Holds public release dates only, keyed `show:id` or `movie:id`.
class ReleaseSchedule {
  static const batch = 30;
  static const recentDays = 7;
  static const _key = 'releaseSchedule.v1';
  final Map<String, ReleaseCheck> _checks = {};
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return;
      DateTime? date(Object? v) =>
          v is int ? DateTime.fromMillisecondsSinceEpoch(v) : null;
      for (final row in (jsonDecode(raw) as Map<String, dynamic>).entries) {
        final [checked, next, last, ended] = row.value as List;
        _checks[row.key] = (
          checked: date(checked)!, next: date(next), last: date(last),
          ended: ended == true,
        );
      }
    } catch (_) {
      // Rebuilt by the next checks.
    }
  }

  Future<void> save() async {
    if (_checks.length > 4000) {
      final oldest = _checks.keys.toList()
        ..sort((a, b) => _checks[a]!.checked.compareTo(_checks[b]!.checked));
      oldest.take(_checks.length - 4000).forEach(_checks.remove);
    }
    await (await SharedPreferences.getInstance()).setString(_key, jsonEncode({
      for (final e in _checks.entries)
        e.key: [
          e.value.checked.millisecondsSinceEpoch,
          e.value.next?.millisecondsSinceEpoch,
          e.value.last?.millisecondsSinceEpoch,
          e.value.ended,
        ],
    }));
  }

  void record(String id, ReleaseCheck check) => _checks[id] = check;

  bool _active(ReleaseCheck c, DateTime from, DateTime to) =>
      [c.next, c.last].any((d) => d != null && !d.isBefore(from) && !d.isAfter(to));

  bool _stale(ReleaseCheck c, DateTime now) =>
      now.difference(c.checked) >
      (c.ended
          ? const Duration(days: 30)
          : c.next != null
          ? const Duration(days: 1)
          : const Duration(days: 3));

  /// Titles releasing between [from] and [to], plus one batch of those not yet
  /// checked (in the given order) or checked longest ago.
  ({List<String> due, bool more}) select(
    Iterable<String> ids, {
    required DateTime now, required DateTime from, required DateTime to,
  }) {
    final active = <String>[], fresh = <String>[], stale = <String>[];
    for (final id in ids.toSet()) {
      final check = _checks[id];
      if (check == null) {
        fresh.add(id);
      } else if (_active(check, from, to)) {
        active.add(id);
      } else if (_stale(check, now)) {
        stale.add(id);
      }
    }
    stale.sort((a, b) => _checks[a]!.checked.compareTo(_checks[b]!.checked));
    return (
      due: [...active, ...[...fresh, ...stale].take(batch)],
      more: fresh.length + stale.length > batch,
    );
  }
}
