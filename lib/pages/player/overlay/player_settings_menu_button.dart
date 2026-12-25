import 'package:petal/pages/player/overlay/player_glass_panel.dart';
import 'package:media_kit/media_kit.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart' show MethodChannel;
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
      context, anchor: anchor, title: 'Player options',
      actions: [
        PlayerMenuAction(label: 'Keyboard shortcuts',
          icon: const Icon(LucideIcons.info), onPressed: () => selection = 'shortcuts'),
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
          PlayerMenuAction(label: 'Cast screen · Android settings', icon: const Icon(LucideIcons.cast), onPressed: () => selection = 'cast'),
        PlayerMenuAction(label: 'Take screenshot',
          icon: const Icon(LucideIcons.camera), onPressed: () => selection = 'screenshot'),
      ],
    );
    if (!context.mounted) return;
    if (selection == 'shortcuts') {
      await showPlayerGlassPanel<void>(context, anchor: anchor, title: 'Keyboard shortcuts',
        builder: (_) => const Column(crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12, children: [
            Text('Space / K / Gamepad A   Play or pause'),
            Text('← / → or J / L   Seek 10 seconds'),
            Text('↑ / ↓   Volume · M   Mute'),
            Text('S   Subtitles · F   Fullscreen · Esc   Exit'),
            Text('+ / −   Playback speed'),
            Text('[ / ]   Subtitle delay'),
          ]));
    } else if (selection == 'cast') {
      try {
        if (await const MethodChannel('petal/display').invokeMethod<bool>('cast') == true) return;
      } catch (_) {}
      if (context.mounted) showToast(context: context, builder: (_, _) => const Text('Screen casting is unavailable on this device.'));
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
    label: 'Player options',
    onTap: () => _open(context),
    icon: const Icon(LucideIcons.settings2, size: 20),
  );
}
