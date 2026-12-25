import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'dart:async';

import 'package:petal/api/playback_volume_store.dart';
import 'package:media_kit/media_kit.dart';
import 'package:petal/pages/player/overlay/control_button.dart';
import 'package:petal/theme/app_typography.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class VolumeButton extends StatefulWidget {
  final Player player;
  const VolumeButton({super.key, required this.player});

  @override
  State<VolumeButton> createState() => _VolumeButtonState();
}

class _VolumeButtonState extends State<VolumeButton> {
  bool _hovered = false;
  double _volume = 100;
  StreamSubscription<double>? _volumeSub;

  @override
  void initState() {
    super.initState();
    _volume = widget.player.state.volume;
    _volumeSub = widget.player.stream.volume.listen((v) {
      if (mounted) setState(() => _volume = v);
    });
  }

  void _setVolume(double volume) {
    setState(() => _volume = volume);
    PlaybackVolumeStore.instance.save(volume).catchError((Object _) {});
    widget.player.setVolume(volume);
  }

  @override
  void dispose() {
    _volumeSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ControlButton(
            label: _volume == 0 ? 'Unmute' : 'Mute',
            icon: Icon(
              size: AppTypography.normalIconSize,
              _volume == 0
                  ? LucideIcons.volumeX
                  : _volume < 50
                  ? LucideIcons.volume1
                  : LucideIcons.volume2,
            ),
            onTap: () => _setVolume(
              _volume == 0 ? PlaybackVolumeStore.instance.audibleVolume : 0,
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            child: IgnorePointer(
              ignoring: !_hovered,
              child: Row(
                children: [
                  SizedBox(
                    width: _hovered ? 100 : 0,
                    child: Opacity(
                      opacity: _hovered ? 1.0 : 0.0,
                      child: !_hovered ? const SizedBox.shrink() : glass.GlassSlider(
                        useOwnLayer: true,
                        // The slider is 2r + 16 tall: match the 44 px buttons.
                        thumbRadius: 14,
                        value: (_volume / 100).clamp(0.0, 1.0).toDouble(),
                        activeColor: const Color(0xFFFF80AC),
                        onChanged: (value) => _setVolume(value * 100),
                      ),
                    ),
                  ),
                  Gap(_hovered ? 5 : 0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
