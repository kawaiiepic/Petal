import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/api/playback_preferences.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class PlaybackPreferencesCard extends StatefulWidget {
  const PlaybackPreferencesCard({super.key});
  @override
  State<PlaybackPreferencesCard> createState() =>
      _PlaybackPreferencesCardState();
}

class _PlaybackPreferencesCardState extends State<PlaybackPreferencesCard> {
  final _audio = TextEditingController(),
      _subtitle = TextEditingController(),
      _rate = TextEditingController(),
      _delay = TextEditingController(),
      _size = TextEditingController(),
      _outline = TextEditingController(),
      _bottom = TextEditingController();
  bool _background = true;
  bool _enabled = true, _ready = false;
  String? _message;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = PlaybackPreferences.instance;
    await p.load();
    if (!mounted) return;
    _audio.text = p.audioLanguage;
    _subtitle.text = p.subtitleLanguage;
    _rate.text = '${p.speed}';
    _delay.text = '${p.subtitleDelay}';
    _size.text = '${p.subtitleSize}';
    _outline.text = '${p.subtitleOutline}';
    _bottom.text = '${p.subtitleBottom}';
    _background = p.subtitleBackground;
    setState(() {
      _enabled = p.subtitles;
      _ready = true;
    });
  }

  @override
  void dispose() {
    for (final c in [
      _audio,
      _subtitle,
      _rate,
      _delay,
      _size,
      _outline,
      _bottom,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final rate = double.tryParse(_rate.text),
        delay = double.tryParse(_delay.text);
    final size = double.tryParse(_size.text),
        outline = double.tryParse(_outline.text),
        bottom = double.tryParse(_bottom.text);
    String? problem;
    if (_audio.text.trim().isEmpty || _subtitle.text.trim().isEmpty) {
      problem = 'Enter both audio and subtitle language codes.';
    } else if (rate == null || !rate.isFinite || rate < .25 || rate > 3) {
      problem = 'Choose a playback speed between 0.25 and 3.';
    } else if (delay == null || !delay.isFinite || delay.abs() > 60) {
      problem = 'Enter a subtitle delay between −60 and 60 seconds.';
    } else if (size == null || !size.isFinite || size < 12 || size > 64) {
      problem = 'Choose a subtitle size between 12 and 64.';
    } else if (outline == null ||
        !outline.isFinite ||
        outline < 0 ||
        outline > 6) {
      problem = 'Choose a subtitle outline between 0 and 6.';
    } else if (bottom == null ||
        !bottom.isFinite ||
        bottom < 0 ||
        bottom > 240) {
      problem = 'Choose a bottom offset between 0 and 240.';
    }
    if (problem != null) {
      setState(() => _message = problem);
      return;
    }
    try {
      await PlaybackPreferences.instance.update(
        audio: _audio.text,
        subtitle: _subtitle.text,
        enabled: _enabled,
        rate: rate,
        delay: delay,
        size: size,
        outline: outline,
        bottom: bottom,
        background: _background,
      );
      if (mounted) setState(() => _message = 'Playback preferences saved.');
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not save preferences.');
    }
  }

  @override
  Widget build(BuildContext context) => PetalCard(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          const Text(
            'Playback preferences',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const Text(
            'Language codes such as en, ja, fr. Changes apply to internal playback, including downloads.',
          ),
          const Text('Audio language'),
          PetalTextField(
            controller: _audio,
            placeholder: const Text('Preferred audio language'),
          ),
          const Text('Subtitle language'),
          PetalTextField(
            controller: _subtitle,
            placeholder: const Text('Preferred subtitle language'),
          ),
          Row(
            children: [
              const Expanded(child: Text('Subtitles enabled')),
              PetalSwitch(
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
            ],
          ),
          const Text('Playback speed (0.25–3×)'),
          PetalTextField(controller: _rate),
          const Text('Subtitle delay in seconds (positive = later)'),
          PetalTextField(controller: _delay),
          const Text('Subtitle size (12–64)'),
          PetalTextField(controller: _size, onChanged: (_) => setState(() {})),
          const Text('Subtitle outline (0–6)'),
          PetalTextField(
            controller: _outline,
            onChanged: (_) => setState(() {}),
          ),
          const Text('Subtitle bottom offset (0–240)'),
          PetalTextField(controller: _bottom),
          Row(
            children: [
              const Expanded(child: Text('Subtitle background')),
              PetalSwitch(
                value: _background,
                onChanged: (v) => setState(() => _background = v),
              ),
            ],
          ),
          Text(
            'Subtitle preview',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: double.tryParse(_size.text)?.clamp(12, 64) ?? 32,
              color: Colors.white,
              shadows: [
                for (final o in [
                  const Offset(-1, -1),
                  const Offset(-1, 1),
                  const Offset(1, -1),
                  const Offset(1, 1),
                ])
                  Shadow(
                    color: const Color(0xFF000000),
                    offset:
                        o * (double.tryParse(_outline.text)?.clamp(0, 6) ?? 2),
                  ),
              ],
              backgroundColor: _background
                  ? const Color(0xAA000000)
                  : const Color(0x00000000),
            ),
          ),
          PetalButton.primary(
            onPressed: _ready ? _save : null,
            child: const Text('Save playback preferences'),
          ),
          if (_message != null)
            Semantics(liveRegion: true, child: Text(_message!)),
        ],
      ),
    ),
  );
}
