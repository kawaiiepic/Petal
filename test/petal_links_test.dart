import 'package:flutter_test/flutter_test.dart';
import 'package:petal/router/petal_links.dart';
void main() {
  test('public HTTPS and scheme routes resolve to Petal pages', () {
    expect(PetalLinks.destination(Uri.parse('https://petal-backend.blossomvale.dev/open/show/1399')), '/series?tmdb=1399');
    expect(PetalLinks.destination(Uri.parse('petal://app/open/movie/550')), '/movie?tmdb=550');
    expect(PetalLinks.destination(Uri.parse('/open/discord')), '/settings/appearance');
    expect(PetalLinks.destination(Uri.parse('/open/episode/1399/1/2')), '/episode?tmdb=1399&s=1&e=2');
  });
  test('invalid routes cannot open private pages or arbitrary destinations', () {
    for (final value in ['https://example.com/open/show/1399', '/open/admin', '/open/movie/0', '/open/show/1399?token=secret', 'petal://other/open/discord']) {
      expect(PetalLinks.destination(Uri.parse(value)), isNull);
    }
  });
  test('desktop arguments and one-time pending navigation', () {
    PetalLinks.captureArguments(['petal://app/open/show/1399']);
    expect(PetalLinks.initialLocation, '/open/show/1399');
    PetalLinks.remember('/series?tmdb=1399');
    expect(PetalLinks.takePending(), '/series?tmdb=1399');
    expect(PetalLinks.takePending(), isNull);
  });
}
