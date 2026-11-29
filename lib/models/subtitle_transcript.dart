class SubtitleCue {
  const SubtitleCue(this.start, this.end, this.text);
  final Duration start, end;
  final String text;
}

/// Parses SRT and WebVTT timing blocks without relying on cue numbers.
List<SubtitleCue> parseSubtitleTranscript(String source) {
  final timing = RegExp(r'(\d{1,}:\d{2}:\d{2}[,.]\d{3}|\d{2}:\d{2}\.\d{3})\s+-->\s+(\d{1,}:\d{2}:\d{2}[,.]\d{3}|\d{2}:\d{2}\.\d{3})');
  Duration parseTime(String value) {
    final pieces = value.split(RegExp(r'[:,.]')).map(int.parse).toList();
    return Duration(hours: pieces.length == 4 ? pieces[0] : 0,
      minutes: pieces[pieces.length - 3], seconds: pieces[pieces.length - 2], milliseconds: pieces.last);
  }
  final cues = <SubtitleCue>[];
  for (final block in source.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split(RegExp(r'\n\s*\n'))) {
    final lines = block.split('\n');
    final index = lines.indexWhere(timing.hasMatch);
    if (index < 0 || index + 1 >= lines.length) continue;
    final match = timing.firstMatch(lines[index])!;
    final start = parseTime(match.group(1)!);
    final end = parseTime(match.group(2)!);
    final text = lines.skip(index + 1).join('\n').replaceAll(RegExp(r'<[^>]+>'), '').trim();
    if (end > start && text.isNotEmpty) cues.add(SubtitleCue(start, end, text));
  }
  cues.sort((a, b) => a.start.compareTo(b.start));
  return cues;
}
