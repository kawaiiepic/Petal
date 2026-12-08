import 'package:flutter/foundation.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/social/activity_item.dart';
import 'package:petal/models/social/social_profile.dart';
import 'package:petal/models/social/title_comment.dart';

class SocialApi {
  static final _followUpdates =
      ValueNotifier<({String viewer, Map<String, bool> states})?>(null);
  static Listenable get followUpdates => _followUpdates;

  static bool isFollowing(SocialProfile profile) {
    final updates = _followUpdates.value;
    if (updates == null || updates.viewer != BackendApi.profileCacheKey) {
      return profile.following;
    }
    return updates.states[profile.id] ?? profile.following;
  }

  static Future<List<SocialProfile>> searchProfiles(String query) async {
    final viewer = BackendApi.authState.selectedProfile?.id;
    final response = await BackendApi.dio.get(
      '${Api.ServerUrl}/social/profiles',
      queryParameters: {'q': query, if (viewer != null) 'follower_id': viewer},
    );
    final rows = response.data['result'] as List? ?? const [];
    return rows
        .map((e) => SocialProfile.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  static Future<SocialProfile?> profile(String id) async {
    final viewer = BackendApi.authState.selectedProfile?.id;
    final response = await BackendApi.dio.get(
      '${Api.ServerUrl}/social/profiles/${Uri.encodeComponent(id)}',
      queryParameters: {if (viewer != null) 'follower_id': viewer},
    );
    final row = response.data['result'];
    if (row is! Map) return null;
    return SocialProfile.fromJson(Map<String, dynamic>.from(row));
  }

  static Future<void> setFollowing(String profileId, bool following) async {
    final me = BackendApi.authState.selectedProfile?.id;
    final viewer = BackendApi.profileCacheKey;
    if (me == null || viewer == null || me == profileId) return;
    final url =
        '${Api.ServerUrl}/social/follows/${Uri.encodeComponent(profileId)}';
    if (following) {
      await BackendApi.dio.put(url, data: {'follower_id': me});
    } else {
      await BackendApi.dio.delete(url, queryParameters: {'follower_id': me});
    }
    if (viewer != BackendApi.profileCacheKey) return;
    final previous = _followUpdates.value;
    _followUpdates.value = (
      viewer: viewer,
      states: {
        if (previous != null && previous.viewer == viewer) ...previous.states,
        profileId: following,
      },
    );
  }

  static Future<List<TitleComment>> comments(
    String mediaType,
    int tmdbId,
  ) async {
    final response = await BackendApi.dio.get(
      '${Api.ServerUrl}/social/comments/$mediaType/$tmdbId',
    );
    final rows = response.data['result'] as List? ?? const [];
    return rows
        .map((e) => TitleComment.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  static Future<void> postComment(
    String mediaType,
    int tmdbId,
    String body,
  ) async {
    final me = BackendApi.authState.selectedProfile?.id;
    if (me == null) return;
    await BackendApi.dio.post(
      '${Api.ServerUrl}/social/comments/$mediaType/$tmdbId',
      data: {'profile_id': me, 'body': body},
    );
  }

  static Future<List<ActivityItem>> activity() async {
    final me = BackendApi.authState.selectedProfile?.id;
    if (me == null) return [];
    final response = await BackendApi.dio.get(
      '${Api.ServerUrl}/social/activity',
      queryParameters: {'follower_id': me},
    );
    final rows = response.data['result'] as List? ?? const [];
    return rows
        .map((e) => ActivityItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }
}
