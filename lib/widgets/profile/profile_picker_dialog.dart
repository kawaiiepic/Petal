import 'package:flutter/material.dart' show showModalBottomSheet;
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/ios/petal_action_menu.dart';
import 'package:petal/widgets/ios/petal_status.dart';
import 'package:petal/widgets/profile/profile_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

Future<void> showProfilePicker(BuildContext context) {
  if (!usesTouchMenus(context)) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close profiles',
      pageBuilder: (_, _, _) => const SafeArea(
        minimum: EdgeInsets.all(20),
        child: Center(
          child: SizedBox(width: 440, child: ProfilePickerDialog()),
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x99000000),
    constraints: const BoxConstraints(maxWidth: 540),
    builder: (_) => const SafeArea(
      minimum: EdgeInsets.all(10),
      child: ProfilePickerDialog(sheet: true),
    ),
  );
}

class ProfilePickerDialog extends StatefulWidget {
  const ProfilePickerDialog({super.key, this.sheet = false});
  final bool sheet;
  @override
  State<ProfilePickerDialog> createState() => _ProfilePickerDialogState();
}

class _ProfilePickerDialogState extends State<ProfilePickerDialog> {
  late Future<List<Profile>> _profiles;

  @override
  void initState() {
    super.initState();
    _profiles = BackendApi.profiles();
    BackendApi.profileListRevision.addListener(_reload);
  }

  @override
  void dispose() {
    BackendApi.profileListRevision.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    final request = BackendApi.profiles();
    setState(() {
      _profiles = request;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: colors.background.withValues(alpha: .94),
      ),
      child: PetalCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: SingleChildScrollView(
          primary: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              if (widget.sheet)
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.mutedForeground.withValues(alpha: .55),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: const Text(
                        'Switch profile',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  PetalIconButton(
                    icon: const Icon(
                      LucideIcons.x,
                      semanticLabel: 'Close profiles',
                      size: 20,
                    ),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
              FutureBuilder<List<Profile>>(
                future: _profiles,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: PetalActivityIndicator()),
                    );
                  }
                  if (snapshot.hasError) {
                    return PetalStatus(
                      icon: LucideIcons.wifiOff,
                      title: 'Couldn’t load profiles',
                      action: PetalButton.primary(
                        onPressed: _reload,
                        child: const Text('Retry'),
                      ),
                    );
                  }
                  final profiles = snapshot.requireData;
                  return Column(
                    spacing: 8,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final profile in profiles)
                        ProfileCard(
                          key: ValueKey(profile.id),
                          id: profile.id,
                          name: profile.name,
                          avatar: profile.avatar,
                          onSelect: () {
                            BackendApi.authState.setProfile(profile);
                            Navigator.of(context).pop();
                          },
                        ),
                      if (profiles.length < 3)
                        ProfileCard(
                          id: '',
                          name: 'New profile',
                          avatar: null,
                          add: true,
                          onCreate: BackendApi.addProfile,
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'All 3 profile slots are in use.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(context)
                                  .colorScheme
                                  .mutedForeground,
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
