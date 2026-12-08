import 'package:shared_preferences/shared_preferences.dart';

enum BuiltinAddon {
  openSubtitles('OpenSubtitles', 'Find subtitles'),
  transcript('Subtitle transcript', 'Show transcript');

  const BuiltinAddon(this.label, this.feature);
  final String label, feature;
  String get _key => 'builtin_addon_$name';

  bool installed(SharedPreferences prefs) =>
      prefs.getBool('${_key}_installed') ?? prefs.getBool(_key) ?? false;

  bool active(SharedPreferences prefs) =>
      installed(prefs) && (prefs.getBool(_key) ?? true);

  Future<bool> enabled() async => active(await SharedPreferences.getInstance());

  Future<void> setInstalled(SharedPreferences prefs, bool value) async {
    if (value) await prefs.setBool(_key, true);
    await prefs.setBool('${_key}_installed', value);
  }

  Future<void> setEnabled(bool value) async {
    await (await SharedPreferences.getInstance()).setBool(_key, value);
  }
}
