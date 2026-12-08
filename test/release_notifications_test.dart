import 'package:flutter_test/flutter_test.dart';
import 'package:petal/api/device_release_alerts.dart';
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
  test('same-day episodes get separate alerts and repeated episodes are deduplicated', () {
    UpcomingItem episode(int n) => UpcomingItem(
      tmdbId: 12, showName: 'Only Murders in the Building',
      episodeName: n == 1 ? 'The Changing of the Guard' : 'The Girl with the Curls',
      season: 6, episode: n, airDate: DateTime(2026, 12, 8),
    );
    final items = [episode(1), episode(2), episode(1)];
    final alerts = DeviceReleaseAlerts.releaseSchedule(items, DateTime(2026, 12, 8, 8));
    expect(alerts, hasLength(2));
    expect(alerts.map((a) => a['id']).toSet(), hasLength(2));
    expect(alerts.map((a) => a['title']), everyElement('Only Murders in the Building'));
    expect(alerts.map((a) => a['body']), unorderedEquals([
      'S6 E1 · The Changing of the Guard', 'S6 E2 · The Girl with the Curls',
    ]));
    expect(alerts.map((a) => a['time']), everyElement(DateTime(2026, 12, 8, 9).millisecondsSinceEpoch));
    expect(DeviceReleaseAlerts.releaseSchedule(items, DateTime(2026, 12, 8, 10)), isEmpty);
  });
}
