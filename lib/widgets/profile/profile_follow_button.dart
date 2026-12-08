import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/social_api.dart';
import 'package:petal/models/social/social_profile.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class ProfileFollowButton extends StatefulWidget {
  const ProfileFollowButton({super.key, required this.profile});

  final SocialProfile profile;

  @override
  State<ProfileFollowButton> createState() => _ProfileFollowButtonState();
}

class _ProfileFollowButtonState extends State<ProfileFollowButton> {
  bool _busy = false;
  final _changes = Listenable.merge([
    BackendApi.authState,
    SocialApi.followUpdates,
  ]);

  Future<void> _toggle(bool following) async {
    final viewer = BackendApi.profileCacheKey;
    final id = widget.profile.id;
    setState(() => _busy = true);
    try {
      await SocialApi.setFollowing(id, !following);
    } catch (_) {
      if (mounted &&
          viewer == BackendApi.profileCacheKey &&
          id == widget.profile.id) {
        showToast(
          context: context,
          builder: (_, _) =>
              const Text('Could not update follow status. Try again.'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) {
      if (BackendApi.profileCacheKey == null ||
          BackendApi.authState.selectedProfile?.id == widget.profile.id) {
        return const SizedBox.shrink();
      }
      final following = SocialApi.isFollowing(widget.profile);
      return following
          ? PetalButton.secondary(
              onPressed: _busy ? null : () => _toggle(following),
              leading: const Icon(LucideIcons.check, size: 14),
              child: const Text('Following'),
            )
          : PetalButton.primary(
              onPressed: _busy ? null : () => _toggle(following),
              child: const Text('Follow'),
            );
    },
  );
}
