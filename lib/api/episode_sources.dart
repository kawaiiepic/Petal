import 'dart:io';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/models/downloads/download_entry.dart';
import 'package:petal/models/downloads/download_status.dart';
import 'package:petal/models/episode.dart';
import 'package:petal/models/stream_item.dart';

abstract final class EpisodeSources {
  static List<DownloadEntry> episodes(int id) =>
      DownloadManager.items.value
          .where(
            (e) =>
                e.tmdbId == id &&
                e.isShow &&
                e.status == DownloadStatus.done &&
                e.path != null,
          )
          .toList()
        ..sort(
          (a, b) => a.season == b.season
              ? a.episode!.compareTo(b.episode!)
              : a.season!.compareTo(b.season!),
        );

  static Future<StreamItem?> local(int id, Episode? episode) async {
    final entry = DownloadManager.find(
      tmdbId: id,
      season: episode?.seasonNumber,
      episode: episode?.episodeNumber,
    );
    final path = entry?.path;
    if (entry == null ||
        entry.status != DownloadStatus.done ||
        path == null ||
        path.isEmpty)
      return null;
    try {
      final size = await File(path).length();
      if (size <= 0 ||
          (entry.totalBytes > 0 && size != entry.totalBytes) ||
          entry.status != DownloadStatus.done)
        return null;
      return StreamItem.localFile(
        path: path,
        title: entry.displayName,
        download: entry,
      );
    } on FileSystemException {
      return null;
    }
  }

  // Keep only short labels, never source URLs, tokens or subtitle contents.
  static final _group = RegExp(
    r'-(\w{2,24})(?:\.(?:mkv|mp4|avi))?\s*$',
    caseSensitive: false,
  );
  static final _traits = RegExp(
    r'\b(dual|multi|dubbed|subbed|eng|jpn|ita|spa|fre|ger|atmos|aac|dts|eac3|ac3|sdh|forced)\b',
    caseSensitive: false,
  );
  static List<String> fingerprint(StreamItem stream) {
    final label = '${stream.name} ${stream.title}'.toLowerCase();
    final group = _group.firstMatch(label.split('\n').first)?.group(1);
    return [
      stream.addon.id,
      if (group != null && group != 'dl') 'group:$group',
      ..._traits.allMatches(label).map((m) => m[0]!).toSet(),
    ];
  }

  static Future<Map<String, dynamic>> _read(String profile) async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(
        'showSources.$profile',
      );
      if (raw != null) return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {}
    return {};
  }

  static Future<List<String>> preferred(String? profile, int id) async {
    if (profile == null) return [];
    final data = (await _read(profile))['$id'];
    return data is List ? data.whereType<String>().toList() : [];
  }

  static Future<void> remember(
    String profile,
    int id,
    StreamItem stream,
  ) async {
    if (stream.isLocal || stream.external) return;
    final entries = await _read(profile);
    entries.remove('$id');
    entries['$id'] = fingerprint(stream);
    while (entries.length > 100) {
      entries.remove(entries.keys.first);
    }
    await (await SharedPreferences.getInstance()).setString(
      'showSources.$profile',
      jsonEncode(entries),
    );
  }
}
