import 'package:cached_network_image/cached_network_image.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/api.dart';
import 'package:petal/models/social/social_profile.dart';
import 'package:petal/widgets/profile/profile_follow_button.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class ProfileResultRow extends StatelessWidget {
  final SocialProfile profile;

  const ProfileResultRow({super.key, required this.profile});

  String? get _avatarUrl {
    final avatar = profile.avatar;
    if (avatar == null || avatar.isEmpty) return null;
    if (avatar.startsWith('http')) return avatar;
    return '${Api.ProfileUrl}/$avatar';
  }

  @override
  Widget build(BuildContext context) {
    final initials = profile.name.isNotEmpty
        ? profile.name[0].toUpperCase()
        : '?';
    final url = _avatarUrl;

    final avatar = url == null
        ? Avatar(initials: initials, size: 44)
        : CachedNetworkImage(
            imageUrl: url,
            imageBuilder: (context, provider) =>
                Avatar(initials: initials, provider: provider, size: 44),
            placeholder: (context, _) => Avatar(initials: initials, size: 44),
            errorWidget: (context, _, _) =>
                Avatar(initials: initials, size: 44),
          );

    return Row(
      children: [
        Expanded(
          child: PetalButton.ghost(
            alignment: Alignment.centerLeft,
            onPressed: () =>
                context.push('/profile/${Uri.encodeComponent(profile.id)}'),
            leading: avatar,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.foreground,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 16,
                    color: Theme.of(context).colorScheme.mutedForeground,
                  ),
                ],
              ),
            ),
          ),
        ),
        ProfileFollowButton(profile: profile),
      ],
    );
  }
}
