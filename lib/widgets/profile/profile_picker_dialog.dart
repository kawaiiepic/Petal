import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/widgets/profile/profile_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class ProfilePickerDialog extends StatefulWidget {
  const ProfilePickerDialog({super.key});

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
    final profiles = BackendApi.profiles();
    setState(() {
      _profiles = profiles;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Switch Profile'),
      content: FutureBuilder<List<Profile>>(
        future: _profiles,
        builder: (context, snapshot) {
          if (!snapshot.hasData &&
              snapshot.connectionState != ConnectionState.done) {
            return const Text('Loading profiles…');
          }
          if (snapshot.hasError) {
            return Button(
              style: ButtonVariance.text,
              onPressed: _reload,
              child: const Text('Could not load profiles. Retry'),
            );
          }
          return Wrap(
            spacing: 20,
            runSpacing: 20,
            children: [
              for (final profile in snapshot.data ?? const <Profile>[])
                ProfileCard(
                  key: ValueKey(profile.id),
                  id: profile.id,
                  name: profile.name,
                  avatar: profile.avatar,
                  onSelect: () {
                    BackendApi.authState.setProfile(profile);
                    closeOverlay(context);
                  },
                ),
              ProfileCard(
                id: '',
                name: 'New Profile',
                avatar: null,
                add: true,
                onCreate: BackendApi.addProfile,
              ),
            ],
          );
        },
      ),
    );
  }
}
