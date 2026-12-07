import 'package:shared_preferences/shared_preferences.dart';

enum BuiltinAddon {
  openSubtitles('OpenSubtitles'),
  transcript('Subtitle transcript');

  const BuiltinAddon(this.label);
  final String label;
  String get _key => 'builtin_addon_$name';

  Future<bool> enabled() async =>
      (await SharedPreferences.getInstance()).getBool(_key) ?? true;

  Future<void> setEnabled(bool enabled) async {
    await (await SharedPreferences.getInstance()).setBool(_key, enabled);
  }
}
