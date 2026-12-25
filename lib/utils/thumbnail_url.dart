import 'package:petal/api/api.dart';

/// Size only standard TMDB artwork. Keep proxy routing, signed/third-party URLs,
/// vector logos, and already smaller sources intact.
String thumbnailUrl(String url, int pixels) {
  if (pixels <= 0 || !url.contains('image.tmdb.org')) return url;
  final prefix = '${Api.ServerUrl}/img?url=';
  final proxied = url.startsWith(prefix);
  final source = proxied ? Uri.tryParse(url)?.queryParameters['url'] : url;
  if (source == null || (proxied && Api.proxyImage(source) != url)) return url;
  final match = _tmdb.firstMatch(source);
  if (match == null) return url;
  final current = int.tryParse(match[1]!.substring(1));
  // Match the card's 64-pixel decode buckets to reusable CDN variants.
  final width = switch (pixels) {
    <= 192 => 185,
    <= 320 => 300,
    <= 384 => 342,
    <= 512 => 500,
    _ => 780,
  };
  if (current != null && current <= width) return url;
  final sized = 'https://image.tmdb.org/t/p/w$width/${match[2]}';
  return proxied ? Api.proxyImage(sized) : sized;
}

final _tmdb = RegExp(
  r'^https://image\.tmdb\.org/t/p/(original|w\d+)/([\w.-]+\.(?:jpg|jpeg|png|webp))$',
);
