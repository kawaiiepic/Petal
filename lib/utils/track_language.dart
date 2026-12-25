/// Normalize language names and ISO aliases from media tracks and older settings.
/// Unknown or non-linguistic tracks must not replace a user's saved language.
abstract final class TrackLanguage {
  static const _aliases = {
    'en': ['eng', 'english'],
    'ja': ['jpn', 'jp', 'japanese'],
    'ko': ['kor', 'korean'],
    'zh': ['chi', 'zho', 'chinese', 'cmn'],
    'es': ['spa', 'spanish'],
    'fr': ['fra', 'fre', 'french'],
    'de': ['deu', 'ger', 'german'],
    'pt': ['por', 'portuguese'],
    'ru': ['rus', 'russian'],
    'it': ['ita', 'italian'],
    'vi': ['vie', 'vietnamese'],
    'hi': ['hin', 'hindi'],
    'ar': ['ara', 'arabic'],
  };
  static final _codes = {
    for (final entry in _aliases.entries)
      for (final name in entry.value) name: entry.key,
  };
  static final _tag = RegExp(r'^[a-z]{2,3}(-[a-z0-9]{2,8})*$');
  static final _words = RegExp(r'\b[a-z]{3,}\b');

  static String? normalize(Object? raw) {
    if (raw is! String) return null;
    final value = raw.trim().toLowerCase().replaceAll('_', '-');
    final base = value.split('-').first;
    if (const {'und', 'mul', 'zxx', 'mis', 'unk', 'xxx'}.contains(base))
      return null;
    final tag = (_codes[base] ?? base) + value.substring(base.length);
    return _tag.hasMatch(tag) ? tag : null;
  }

  static bool matches(String? tag, String? title, String preferred) {
    final want = normalize(preferred)?.split('-').first;
    if (want == null) return false;
    if (normalize(tag)?.split('-').first == want) return true;
    return _words
        .allMatches((title ?? '').toLowerCase())
        .any((m) => (_codes[m[0]] ?? m[0]) == want);
  }
}
