import 'package:petal/pages/player/overlay/player_glass_panel.dart';
import 'package:petal/widgets/settings/playback_preferences_card.dart';
import 'package:media_kit/media_kit.dart';
import 'package:petal/pages/player/overlay/control_button.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class PlayerSettingsMenuButton extends StatelessWidget {
  final Player player;
  const PlayerSettingsMenuButton({super.key, required this.player});

  Future<void> _open(BuildContext context) async {
    final anchor = playerMenuAnchor(context);
    String? selection;
    await showPlayerMenu(
      context, anchor: anchor, title: 'Playback settings',
      actions: [
        PlayerMenuAction(label: 'Playback preferences',
          icon: const Icon(LucideIcons.settings2), onPressed: () => selection = 'preferences'),
        PlayerMenuAction(label: 'Keyboard shortcuts',
          icon: const Icon(LucideIcons.info), onPressed: () => selection = 'shortcuts'),
        PlayerMenuAction(label: 'Take screenshot',
          icon: const Icon(LucideIcons.camera), onPressed: () => selection = 'screenshot'),
      ],
    );
    if (!context.mounted) return;
    if (selection == 'preferences') {
      await showPlayerGlassPanel<void>(context, anchor: anchor, title: 'Playback preferences',
        builder: (_) => const PlaybackPreferencesCard());
    } else if (selection == 'shortcuts') {
      await showPlayerGlassPanel<void>(context, anchor: anchor, title: 'Keyboard shortcuts',
        builder: (_) => const Column(crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12, children: [
            Text('Space / K   Play or pause'),
            Text('← / → or J / L   Seek 10 seconds'),
            Text('↑ / ↓   Volume · M   Mute'),
            Text('S   Subtitles · F   Fullscreen · Esc   Exit'),
            Text('+ / −   Playback speed'),
            Text('[ / ]   Subtitle delay'),
          ]));
    } else if (selection == 'screenshot') {
      try {
        final image = await player.screenshot(format: 'image/png');
        if (!context.mounted) return;
        if (image == null || image.isEmpty) throw StateError('No video frame');
        final saved = await FilePicker.saveFile(
          dialogTitle: 'Save screenshot',
          fileName: 'Petal-${DateTime.now().millisecondsSinceEpoch}.png',
          mimeType: 'image/png',
          bytes: image,
        );
        if (saved != null && context.mounted) {
          showToast(context: context, builder: (_, _) => const Text('Screenshot saved'));
        }
      } catch (_) {
        if (context.mounted) {
          showToast(context: context, builder: (_, _) => const Text('Couldn’t save the screenshot. Try again.'));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => ControlButton(
    label: 'Playback settings',
    onTap: () => _open(context),
    icon: const Icon(LucideIcons.settings2, size: 20),
  );
}
