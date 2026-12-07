import 'package:petal/widgets/watch_party_dialog.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/app/petal_app.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/widgets/profile/profile_card.dart';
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
  late Future<List<Profile>> _profilesFuture;

  @override
  void initState() {
    super.initState();
    _profilesFuture = BackendApi.profiles();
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

  void _refreshProfiles() {
    setState(() {
      _profilesFuture = BackendApi.profiles();
    });
  }

  void _selectProfile(Profile profile) {
    setState(() => BackendApi.authState.setProfile(profile));
  }

  Future<void> _openAccount(List<Profile> profiles) async {
    final choice = await ios.showCupertinoModalPopup<String>(
      context: context,
      semanticsDismissible: true,
      builder: (sheet) => ios.CupertinoActionSheet(
        title: const Text('My Account'),
        actions: [
          for (final label in [
            'Customize Home',
            'Addons',
            'Settings',
            'Refresh',
            'Friends',
            'Join watch party',
            'Switch Profile',
            'Log out',
          ])
            ios.CupertinoActionSheetAction(
              isDestructiveAction: label == 'Log out',
              onPressed: () => Navigator.pop(sheet, label),
              child: Text(label),
            ),
        ],
        cancelButton: ios.CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Cancel'),
        ),
      ),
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
      case 'Friends':
        context.push('/friends');
      case 'Join watch party':
        await joinWatchParty(context);
      case 'Switch Profile':
        await _chooseProfile(profiles);
      case 'Log out':
        await BackendApi.signOut();
        if (mounted) context.go('/login');
    }
  }

  Future<void> _chooseProfile(List<Profile> profiles) =>
      ios.showCupertinoDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (sheet) => ios.CupertinoAlertDialog(
          title: const Text('Switch Profile'),
          content: StatefulBuilder(
            builder: (context, refresh) => FutureBuilder<List<Profile>>(
              future: _profilesFuture,
              initialData: profiles,
              builder: (context, snapshot) => Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (final profile in snapshot.data ?? profiles)
                    ProfileCard(
                      id: profile.id,
                      name: profile.name,
                      avatar: profile.avatar,
                      onSelect: () {
                        _selectProfile(profile);
                        Navigator.pop(sheet);
                      },
                    ),
                  if ((snapshot.data ?? profiles).length < 3)
                    ProfileCard(
                      id: '',
                      name: 'New Profile',
                      avatar: '',
                      add: true,
                      onCreate: (name) async {
                        await BackendApi.addProfile(name);
                        if (mounted) _refreshProfiles();
                        if (context.mounted) refresh(() {});
                      },
                    ),
                ],
              ),
            ),
          ),
          actions: [
            ios.CupertinoDialogAction(
              onPressed: () => Navigator.pop(sheet),
              child: const Text('Close'),
            ),
          ],
        ),
      );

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

    return FutureBuilder<List<Profile>>(
      future: _profilesFuture,
      builder: (context, snapshot) {
        final profiles = snapshot.data ?? const <Profile>[];

        return ios.CupertinoButton(
          padding: EdgeInsets.zero,
          alignment: widget.horizontal
              ? Alignment.centerLeft
              : Alignment.center,
          onPressed: () => _openAccount(profiles),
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
