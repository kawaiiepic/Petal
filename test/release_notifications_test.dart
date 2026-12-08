import 'package:flutter_test/flutter_test.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/upcoming_item.dart';

void main() {
  test('identify releases by media and episode and match the local calendar day', () {
    UpcomingItem item(MediaType type, int number) => UpcomingItem(
      type: type, tmdbId: 12, showName: 'Title', episodeName: 'Premiere',
      season: 1, episode: number, airDate: DateTime(2026, 12, 7),
    );
    final episode = item(MediaType.show, 1);
    expect(episode.releasesOn(DateTime(2026, 12, 7, 23, 59)), isTrue);
    expect(episode.releasesOn(DateTime(2026, 12, 8)), isFalse);
    expect(episode.releaseKey, isNot(item(MediaType.movie, 1).releaseKey));
    expect(episode.releaseKey, isNot(item(MediaType.show, 2).releaseKey));
    expect(episode.notificationLabel, 'Title · S1E1 · Premiere');
  });
}
