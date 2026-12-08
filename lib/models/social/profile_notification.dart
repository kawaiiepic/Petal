import 'package:petal/models/media_type.dart';

enum ProfileNotificationKind { watchlistAdded, following, newFollower }

class ProfileNotification {
  const ProfileNotification({
    required this.id,
    required this.kind,
    required this.createdAt,
    this.profileId,
    this.profileName,
    this.tmdbId,
    this.mediaType,
  });

  final int id;
  final ProfileNotificationKind kind;
  final DateTime createdAt;
  final String? profileId, profileName;
  final int? tmdbId;
  final MediaType? mediaType;

  static ProfileNotification? fromJson(Map row) {
    final kind = switch (row['kind']) {
      'following' => ProfileNotificationKind.following,
      'new_follower' => ProfileNotificationKind.newFollower,
      'watchlist_added' => ProfileNotificationKind.watchlistAdded,
      _ => null,
    };
    final id = row['id'];
    final timestamp = row['created_at'];
    if (kind == null || id is! int || timestamp is! int) return null;
    return ProfileNotification(
      id: id,
      kind: kind,
      createdAt: DateTime.fromMillisecondsSinceEpoch(timestamp * 1000),
      profileId: row['other_profile_id'] as String?,
      profileName: row['other_profile_name'] as String?,
      tmdbId: row['tmdb_id'] as int?,
      mediaType: switch (row['media_type']) {
        'movie' => MediaType.movie,
        'show' => MediaType.show,
        _ => null,
      },
    );
  }
}
