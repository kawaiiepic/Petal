import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppTheme {
  static final ValueNotifier<ThemeMode> mode = ValueNotifier(ThemeMode.system);

  /// Artwork supplies the colour; controls stay monochrome.
  static final lightScheme = ColorSchemes.lightNeutral.copyWith(
    primary: () => const Color(0xFF1C1C1E),
    primaryForeground: () => const Color(0xFFFFFFFF),
    background: () => const Color(0xFFFFFFFF),
    mutedForeground: () => const Color(0xFF68686E),
  );

  static final darkScheme = ColorSchemes.darkNeutral.copyWith(
    primary: () => const Color(0xFFFFFFFF),
    primaryForeground: () => const Color(0xFF000000),
    background: () => const Color(0xFF000000),
    card: () => const Color(0xFF1C1C1E),
    popover: () => const Color(0xFF242426),
    secondary: () => const Color(0xFF2C2C2E),
    muted: () => const Color(0xFF1C1C1E),
    mutedForeground: () => const Color(0xFFA1A1A8),
    accent: () => const Color(0xFF2C2C2E),
    border: () => const Color(0xFF3A3A3C),
    input: () => const Color(0xFF3A3A3C),
  );

  static final desktopDarkScheme = darkScheme.copyWith(
    background: () => const Color(0xFF101113),
    card: () => const Color(0xFF1B1D20),
    popover: () => const Color(0xFF25272B),
  );

  /// Switches need a colour of their own: a monochrome track would hide the
  /// white thumb.
  static const switchOn = Color(0xFF34C759);

  static const _prefsKey = 'theme_mode';

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_prefsKey);
    mode.value = ThemeMode.values.firstWhere(
      (m) => m.name == stored,
      orElse: () => ThemeMode.system,
    );
  }

  static Future<void> set(ThemeMode value) async {
    mode.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, value.name);
  }
}
