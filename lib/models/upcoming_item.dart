import 'package:petal/models/media_type.dart';

class UpcomingItem {
  final MediaType type;
  final int tmdbId;
  final String showName;
  final String episodeName;
  final int season;
  final int episode;
  final DateTime airDate;
  final String? image;

  const UpcomingItem({
    this.type = MediaType.show,
    required this.tmdbId,
    required this.showName,
    required this.episodeName,
    required this.season,
    required this.episode,
    required this.airDate,
    this.image,
  });
}

extension ReleaseNotificationItem on UpcomingItem {
  String get releaseKey => '${type.name}:$tmdbId:$season:$episode';

  bool releasesOn(DateTime day) =>
      airDate.year == day.year && airDate.month == day.month && airDate.day == day.day;

  String get notificationLabel => type == MediaType.movie
      ? showName
      : '$showName · S${season}E$episode · $episodeName';
}
