import 'package:petal/widgets/watch_party_dialog.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:petal/widgets/profile/social_avatar.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/app/petal_app.dart';
import 'package:petal/widgets/profile/profile_picker_dialog.dart';
import 'package:petal/widgets/ios/petal_action_menu.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class UserProfile extends StatefulWidget {
  const UserProfile({
    super.key,
    this.horizontal = false,
    this.avatarOnly = false,
    this.iconColor,
  });

  final bool horizontal;
  final bool avatarOnly;
  final Color? iconColor;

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

  Future<void> _openAccount(BuildContext anchor) async {
    final choice = await showPetalActionMenu<String>(
      anchor,
      title: BackendApi.authState.selectedProfile?.name ?? 'My Account',
      destructive: 'Log out',
      options: const {
        'Switch Profile': 'Switch profile',
        'Customize Home': 'Customize Home',
        'Addons': 'Add-ons',
        'Settings': 'Settings',
        'Refresh': 'Refresh',
        'Notifications': 'Notifications',
        'Friends': 'Friends',
        'Join watch party': 'Join watch party',
        'Log out': 'Log out',
      },
    );
    if (!mounted) return;
    switch (choice) {
      case 'Customize Home':
        context.push('/home-layout');
      case 'Addons':
        context.push('/addons');
      case 'Settings':
        context.push('/settings');
      case 'Refresh':
        PetalApp.refreshTriggerKey.currentState?.refresh();
      case 'Notifications':
        context.push('/notifications');
      case 'Friends':
        context.push('/friends');
      case 'Join watch party':
        await joinWatchParty(context);
      case 'Switch Profile':
        await showProfilePicker(context);
      case 'Log out':
        await BackendApi.signOut();
        if (mounted) context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final avatarSize = widget.avatarOnly
        ? 38.0
        : widget.horizontal
        ? 26.0
        : 32.0;
    final profile = BackendApi.authState.selectedProfile;
    final avatar = profile == null
        ? Icon(
            RadixIcons.avatar,
            size: avatarSize,
            color: widget.iconColor ?? Theme.of(context).colorScheme.foreground,
          )
        : SocialAvatar(
            name: profile.name,
            avatar: profile.avatar,
            foreground: widget.iconColor,
            size: avatarSize,
          );
    final name = Text(
      profile?.name ?? (widget.horizontal ? 'Account' : ''),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: Theme.of(context).colorScheme.foreground,
        fontSize: widget.horizontal ? 14 : 12,
        fontWeight: FontWeight.w600,
      ),
    );

    return ios.CupertinoButton(
      padding: EdgeInsets.zero,
      alignment: widget.horizontal ? Alignment.centerLeft : Alignment.center,
      onPressed: () => _openAccount(context),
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
                Icon(
                  LucideIcons.chevronsUpDown,
                  size: 16,
                  color: Theme.of(context).colorScheme.mutedForeground,
                  semanticLabel: 'Account menu',
                ),
              ],
            )
          : Column(mainAxisSize: MainAxisSize.min, children: [avatar, name]),
    );
  }
}
