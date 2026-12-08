import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/social/social_profile.dart';

typedef PartyInvite = ({String code, String name});
typedef FriendsList = ({
  List<SocialProfile> friends,
  Set<String> invited,
  List<PartyInvite> invitations,
  String? hosting,
});

class PartyFriends {
  static String _url(String profile) =>
      '${Api.ServerUrl}/watch-parties/friends/${Uri.encodeComponent(profile)}';

  static Future<FriendsList> load(String profile) async {
    final response = await BackendApi.dio.get('${_url(profile)}/list');
    final rows = (response.data['friends'] as List)
        .cast<Map<String, dynamic>>();
    return (
      friends: rows.map(SocialProfile.fromJson).toList(),
      invited: {
        for (final row in rows)
          if (row['invited'] == 1) row['id'] as String,
      },
      invitations: [
        for (final row in response.data['invitations'] as List)
          (code: row['code'] as String, name: row['name'] as String),
      ],
      hosting: response.data['hosting'] as String?,
    );
  }

  static Future<void> invite(
    String profile,
    String code,
    String recipient,
  ) async {
    await BackendApi.dio.put(
      '${_url(profile)}/invite/$code/${Uri.encodeComponent(recipient)}',
    );
  }

  static Future<void> dismiss(String profile, String code) async {
    await BackendApi.dio.delete('${_url(profile)}/inbox/$code');
  }
}
