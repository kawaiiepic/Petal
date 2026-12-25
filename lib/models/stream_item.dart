import 'package:petal/models/addon.dart';
import 'package:petal/models/downloads/download_entry.dart';

class StreamItem {
  final String name;
  final String title;
  final String url;
  final bool external;
  final Addon addon;
  final DownloadEntry? download;
  bool get isLocal => Uri.tryParse(url)?.scheme == 'file';

  String get providerName {
    final label = addon.manifest?['name'];
    if (label is String && label.trim().isNotEmpty) return label.trim();
    final host = Uri.tryParse(addon.baseUrl)?.host;
    return host != null && host.isNotEmpty ? host : 'Source';
  }

  /// The actual file's label. Pack names above it can describe other episodes.
  String get fileLabel => _fileLabel(title);

  static String _fileLabel(String title) {
    final lines = title
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final stats = lines.indexWhere((line) => line.startsWith('👤'));
    if (stats > 0) return lines[stats - 1];
    return lines.lastWhere(
      (line) => _videoFile.hasMatch(line),
      orElse: () => title,
    );
  }

  static final _videoFile = RegExp(
    r'\.(mkv|mp4|avi|webm|m4v)$',
    caseSensitive: false,
  );
  static final _episodeTag = RegExp(
    r'S(\d{1,2})[\s._-]*E(\d{1,3})(?!\d)',
    caseSensitive: false,
  );

  // Optional parsed fields
  final int? season;
  final int? episode;

  StreamItem({
    required this.name,
    required this.title,
    required this.url,
    required this.external,
    required this.addon,
    this.season,
    this.episode,
    this.download,
  });

  factory StreamItem.localFile({
    required String path,
    required String title,
    DownloadEntry? download,
  }) => StreamItem(
    name: title,
    title: title,
    url: Uri.file(path).toString(),
    external: false,
    addon: Addon(
      id: 'local',
      userId: '',
      manifestUrl: '',
      baseUrl: '',
      forced: 0,
    ),
    download: download,
  );

  factory StreamItem.fromJson(Map<String, dynamic> json, Addon addon) {
    final name = json['name'] ?? '';
    final title = json['title'] ?? json['description'] ?? '';
    final url = json['url'] ?? json['externalUrl'] ?? '';
    final external = json['externalUrl'] != null;

    int? season;
    int? episode;

    // Prefer the file's own S01E02 tag over the pack's.
    final match =
        _episodeTag.firstMatch(_fileLabel(title)) ??
        _episodeTag.firstMatch(title);

    if (match != null) {
      season = int.tryParse(match.group(1)!);
      episode = int.tryParse(match.group(2)!);
    }

    return StreamItem(
      name: name,
      title: title,
      url: url,
      external: external,
      addon: addon,
      season: season,
      episode: episode,
    );
  }
}
