import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/app/petal_app.dart';
import 'package:petal/widgets/profile/profile_picker_dialog.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class UserProfile extends StatefulWidget {
  const UserProfile({
    super.key,
    this.horizontal = false,
    this.avatarOnly = false,
  });

  final bool horizontal;
  final bool avatarOnly;

  @override
  State<UserProfile> createState() => _UserProfileState();
}

class _UserProfileState extends State<UserProfile> {
  @override
  void initState() {
    super.initState();
    BackendApi.authState.addListener(_onAuthStateChanged);
  }

  @override
  void dispose() {
    BackendApi.authState.removeListener(_onAuthStateChanged);
    super.dispose();
  }

  void _onAuthStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final avatarSize = widget.avatarOnly
        ? 38.0
        : widget.horizontal
        ? 26.0
        : 32.0;
    final profile = BackendApi.authState.selectedProfile;
    final fallback = Icon(
      RadixIcons.avatar,
      size: avatarSize,
      color: widget.avatarOnly ? Colors.white : null,
    );
    final avatar = profile?.avatar != null
        ? CachedNetworkImage(
            imageUrl: '${Api.ProfileUrl}/${profile?.avatar}',
            placeholder: (_, _) => fallback,
            errorWidget: (_, _, _) => fallback,
            imageBuilder: (context, imageProvider) => widget.avatarOnly
                ? ClipOval(
                    child: Image(
                      image: imageProvider,
                      width: avatarSize,
                      height: avatarSize,
                      fit: BoxFit.cover,
                    ),
                  )
                : Avatar(
                    initials: '',
                    provider: imageProvider,
                    size: avatarSize,
                    badge: const AvatarBadge(size: 8, color: Colors.green),
                  ),
          )
        : fallback;
    final name = Text(
      profile?.name ?? (widget.horizontal ? 'Account' : ''),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
    );

    return Builder(
      builder: (buttonContext) {
        return Button(
          alignment: widget.horizontal
              ? Alignment.centerLeft
              : Alignment.center,
          style: widget.horizontal
              ? ButtonVariance.text.withPadding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                )
              : ButtonVariance.text,
          onPressed: () {
            showDropdown(
              context: buttonContext,
              builder: (context) {
                return DropdownMenu(
                  children: [
                    MenuLabel(child: Text('My Account')),
                    MenuDivider(),
                    MenuButton(
                      onPressed: (_) => buttonContext.push('/home-layout'),
                      child: const Text('Customize Home'),
                    ),
                    MenuButton(
                      onPressed: (_) => buttonContext.go('/addons'),
                      child: const Text('Addons'),
                    ),
                    MenuButton(
                      onPressed: (_) async => PetalApp
                          .rootNavigatorKey
                          .currentContext
                          ?.push('/settings'),
                      child: const Text('Settings'),
                    ),
                    MenuDivider(),
                    MenuButton(
                      onPressed: (_) async {
                        PetalApp.refreshTriggerKey.currentState!.refresh();
                      },
                      child: const Text('Refresh'),
                    ),
                    MenuButton(
                      child: Text('Switch Profile'),
                      onPressed: (context) {
                        showOverlay(
                          buttonContext,
                          DialogConfiguration(),
                          builder: (_) => const ProfilePickerDialog(),
                        );
                      },
                    ),
                    MenuButton(
                      onPressed: (_) async {
                        await BackendApi.signOut();

                        if (context.mounted) context.go('/login');
                      },
                      child: const Text('Log out'),
                    ),
                  ],
                );
              },
            );
          },
          child: widget.avatarOnly
              ? Semantics(
                  label: 'Account',
                  child: SizedBox.square(
                    dimension: 44,
                    child: Center(child: avatar),
                  ),
                )
              : widget.horizontal
              ? Row(
                  spacing: 8,
                  children: [
                    avatar,
                    Expanded(child: name),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [avatar, name],
                ),
        );
      },
    );
  }
}
