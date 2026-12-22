import 'package:collection/collection.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/widgets/avatar_crop_dialog.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/profile/social_avatar.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class ProfileCard extends StatelessWidget {
  final String id;
  final String name;
  final String? avatar;
  final bool add;
  final VoidCallback? onSelect;
  final Future<void> Function(String username)? onCreate;

  const ProfileCard({
    super.key,
    required this.name,
    required this.avatar,
    this.add = false,
    this.onSelect,
    this.onCreate,
    required this.id,
  });

  Future<void> _photo(BuildContext context) async {
    final owner = BackendApi.profileCacheKey;
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      if (file == null || !context.mounted) return;
      final bytes = await file.readAsBytes();
      if (!context.mounted || owner != BackendApi.profileCacheKey) return;
      await ios.showCupertinoDialog<void>(
        context: context,
        builder: (_) => AvatarCropDialog(image: bytes, owner: owner),
      );
    } catch (_) {
      if (context.mounted) {
        showToast(
          context: context,
          builder: (_, _) =>
              const Text('Couldn’t open this photo. Try another image.'),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = !add && BackendApi.authState.selectedProfile?.id == id;
    final colors = Theme.of(context).colorScheme;
    if (add)
      return PetalButton.outline(
        leading: const Icon(LucideIcons.plus, size: 20),
        onPressed: onCreate == null
            ? null
            : () => ios.showCupertinoDialog<void>(
                context: context,
                builder: (_) => _CreateProfile(create: onCreate!),
              ),
        child: Text(name),
      );
    return Semantics(
      selected: active,
      child: PetalButton.card(
        leading: SocialAvatar(name: name, avatar: avatar, size: 46),
        trailing: Icon(
          active ? LucideIcons.camera : LucideIcons.chevronRight,
          size: 19,
          color: active ? colors.primary : colors.mutedForeground,
        ),
        onPressed: active ? () => _photo(context) : onSelect,
        child: ValueListenableBuilder(
          valueListenable: BackendCache.sessions,
          builder: (context, sessions, _) {
            final session = sessions.firstWhereOrNull((s) => s.profileId == id);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Text(
                  name,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 17,
                  ),
                ),
                if (active)
                  Text(
                    'Current · Change photo',
                    maxLines: 3,
                    style: TextStyle(color: colors.primary, fontSize: 14),
                  ),
                if (session != null)
                  Text(
                    [
                      session.playing ? 'Watching' : 'Paused',
                      session.title,
                      if (session.isShow)
                        'S${session.season} · E${session.episode}',
                    ].join(' · '),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.mutedForeground,
                      fontSize: 13,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CreateProfile extends StatefulWidget {
  const _CreateProfile({required this.create});
  final Future<void> Function(String) create;
  @override
  State<_CreateProfile> createState() => _CreateProfileState();
}

class _CreateProfileState extends State<_CreateProfile> {
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a profile name.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.create(name);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted)
        setState(() {
          _busy = false;
          _error = 'Couldn’t create this profile. Check your connection and try again.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => ios.CupertinoAlertDialog(
    title: const Text('New profile'),
    content: Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          PetalTextField(
            controller: _name,
            autofocus: true,
            enabled: !_busy,
            placeholder: const Text('Profile name'),
            textInputAction: ios.TextInputAction.done,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) Semantics(liveRegion: true, child: Text(_error!)),
        ],
      ),
    ),
    actions: [
      ios.CupertinoDialogAction(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      ios.CupertinoDialogAction(
        isDefaultAction: true,
        onPressed: _busy ? null : _submit,
        child: Text(_busy ? 'Creating…' : 'Create'),
      ),
    ],
  );
}
