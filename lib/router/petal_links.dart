/// Maps public, allowlisted links to existing Petal routes.
class PetalLinks {
  static const host = 'petal-backend.blossomvale.dev';
  static String? initialLocation;
  static String? _pending;

  static String? destination(Uri uri) {
    if (uri.hasScheme) {
      final https = uri.scheme == 'https' && uri.host == host && !uri.hasPort;
      final custom = uri.scheme == 'petal' && uri.host == 'app' && !uri.hasPort;
      if ((!https && !custom) || uri.userInfo.isNotEmpty) return null;
    } else if (uri.hasAuthority) {
      return null;
    }
    if (uri.hasQuery || uri.hasFragment) return null;
    final parts = uri.pathSegments;
    if (parts.length == 2 && parts[0] == 'open' && parts[1] == 'discord') {
      return '/settings/appearance';
    }
    if (parts.length < 3 || parts[0] != 'open') return null;
    final id = parts[2];
    if (!RegExp(r'^[1-9][0-9]{0,9}$').hasMatch(id)) return null;
    if (parts.length == 3 && (parts[1] == 'movie' || parts[1] == 'show')) {
      return Uri(path: parts[1] == 'movie' ? '/movie' : '/series',
          queryParameters: {'tmdb': id}).toString();
    }
    if (parts.length == 5 && parts[1] == 'episode' &&
        RegExp(r'^[0-9]{1,4}$').hasMatch(parts[3]) &&
        RegExp(r'^[1-9][0-9]{0,4}$').hasMatch(parts[4])) {
      return Uri(path: '/episode', queryParameters: {
        'tmdb': id, 's': parts[3], 'e': parts[4],
      }).toString();
    }
    return null;
  }

  static void captureArguments(List<String> args) {
    for (final value in args) {
      final uri = Uri.tryParse(value);
      if (uri != null && uri.hasScheme && destination(uri) != null) {
        initialLocation = uri.path;
        return;
      }
    }
  }

  static void remember(String destination) => _pending = destination;

  static String? takePending() {
    final result = _pending;
    _pending = null;
    return result;
  }
}
