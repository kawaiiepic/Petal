import 'dart:convert';
import 'package:petal/utils/track_language.dart';

import 'package:shared_preferences/shared_preferences.dart';

/// Persist language tags only. Native track IDs and file contents are media-specific.
class ShowTracks {
  final String profile;
  final int show;
  String? audio, subtitle;
  bool? enabled;
  ShowTracks(this.profile, this.show);
  String get _key => 'showTracks.$profile';

  Future<Map<String, dynamic>> _read() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw != null) return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {}
    return {};
  }

  Future<void> load() async {
    final row = (await _read())['$show'];
    if (row is! Map) return;
    audio = TrackLanguage.normalize(row['audio']);
    subtitle = TrackLanguage.normalize(row['subtitle']);
    if (row['enabled'] case final bool v) enabled = v;
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    final rows = await _read();
    rows.remove('$show');
    rows['$show'] = {
      'audio': TrackLanguage.normalize(audio),
      'subtitle': TrackLanguage.normalize(subtitle),
      'enabled': enabled,
    };
    while (rows.length > 100) {
      rows.remove(rows.keys.first);
    }
    await prefs.setString(_key, jsonEncode(rows));
  }
}
