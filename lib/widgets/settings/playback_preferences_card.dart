import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/api/playback_preferences.dart';
import 'package:petal/api/seek_preview.dart';
import 'package:petal/utils/track_language.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class PlaybackPreferencesCard extends StatefulWidget {
  const PlaybackPreferencesCard({super.key, this.onSaveAvailable});
  final ValueChanged<VoidCallback?>? onSaveAvailable;

  @override
  State<PlaybackPreferencesCard> createState() =>
      _PlaybackPreferencesCardState();
}

class _PlaybackPreferencesCardState extends State<PlaybackPreferencesCard> {
  static const _languages = {
    'en': 'English',
    'ja': 'Japanese',
    'es': 'Spanish',
    'fr': 'French',
    'de': 'German',
    'it': 'Italian',
    'pt': 'Portuguese',
    'ko': 'Korean',
    'zh': 'Chinese',
    'hi': 'Hindi',
    'ar': 'Arabic',
  };
  static const _speeds = {
    '0.25': '0.25×',
    '0.5': '0.5×',
    '0.75': '0.75×',
    '1': 'Normal (1×)',
    '1.25': '1.25×',
    '1.5': '1.5×',
    '1.75': '1.75×',
    '2': '2×',
    '2.5': '2.5×',
    '3': '3×',
  };

  final _audio = TextEditingController();
  final _subtitle = TextEditingController();
  final _rate = TextEditingController();
  final _delay = TextEditingController();
  final _custom = <TextEditingController>{};
  late double _size, _outline, _bottom;
  late bool _background, _enabled, _preferDownloads, _autoRecover, _seekPreviews, _skipBackSubtitles;
  late SourceMode _source;
  late ChapterMode _chapters;
  late int _countdown;
  bool _ready = false, _saving = false;
  String? _message;
  int _revision = 0;
  final _feedback = GlobalKey();

  static String _number(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString();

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
    _rate.text = _number(p.speed);
    _delay.text = _number(p.subtitleDelay);
    _size = p.subtitleSize;
    _outline = p.subtitleOutline;
    _bottom = p.subtitleBottom;
    _background = p.subtitleBackground;
    _enabled = p.subtitles;
    _source = p.sourceMode;
    _preferDownloads = p.preferDownloads;
    _autoRecover = p.autoRecover;
    _seekPreviews = p.seekPreviews;
    _skipBackSubtitles = p.skipBackSubtitles;
    _countdown = p.autoplaySeconds;
    _chapters = p.chapterMode;
    if (!_languages.containsKey(_audio.text)) _custom.add(_audio);
    if (!_languages.containsKey(_subtitle.text)) _custom.add(_subtitle);
    if (!_speeds.containsKey(_rate.text)) _custom.add(_rate);
    setState(() => _ready = true);
  }

  @override
  void dispose() {
    for (final c in [_audio, _subtitle, _rate, _delay]) {
      c.dispose();
    }
    super.dispose();
  }

  void _change(VoidCallback apply) {
    setState(apply);
    _edited('');
  }

  void _edited(String _) {
    _revision++;
    if (_message != null) setState(() => _message = null);
    if (!_saving) widget.onSaveAvailable?.call(_save);
  }

  void _reportProblem(String problem) {
    setState(() => _message = problem);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _feedback.currentContext;
      if (target != null) Scrollable.ensureVisible(target, alignment: .5);
    });
  }

  Future<void> _save() async {
    if (_saving || !_ready || !mounted) return;
    FocusScope.of(context).focusedChild?.unfocus();
    final revision = _revision;
    final rate = double.tryParse(_rate.text);
    final delay = double.tryParse(_delay.text);
    String? problem;
    if (TrackLanguage.normalize(_audio.text) == null || TrackLanguage.normalize(_subtitle.text) == null) {
      problem = 'Enter valid audio and subtitle language codes, such as en or pt-BR.';
    } else if (rate == null || !rate.isFinite || rate < .25 || rate > 3) {
      problem = 'Choose a playback speed between 0.25 and 3.';
    } else if (delay == null || !delay.isFinite || delay.abs() > 60) {
      problem = 'Enter a subtitle delay between −60 and 60 seconds.';
    }
    if (problem != null) {
      _reportProblem(problem);
      return;
    }
    setState(() => _saving = true);
    widget.onSaveAvailable?.call(null);
    var saved = false;
    try {
      await PlaybackPreferences.instance.update(
        audio: _audio.text,
        subtitle: _subtitle.text,
        enabled: _enabled,
        rate: rate,
        delay: delay,
        size: _size,
        outline: _outline,
        bottom: _bottom,
        background: _background,
        sourceMode: _source,
        preferDownloads: _preferDownloads,
        autoRecover: _autoRecover,
        seekPreviews: _seekPreviews,
        skipBackSubtitles: _skipBackSubtitles,
        autoplaySeconds: _countdown,
        chapterMode: _chapters,
      );
      saved = true;
      if (mounted && revision == _revision) {
        setState(() => _message = 'Playback preferences saved.');
      }
    } catch (_) {
      if (mounted) _reportProblem('Could not save preferences.');
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        if (!saved || revision != _revision) widget.onSaveAvailable?.call(_save);
      }
    }
  }

  Widget _row(String title, Widget control) => Row(
    children: [
      Expanded(child: Text(title)),
      const SizedBox(width: 8),
      Expanded(
        child: Align(
          alignment: Alignment.centerRight,
          child: Semantics(label: title, child: control),
        ),
      ),
    ],
  );

  Widget _preset(
    String title,
    TextEditingController controller,
    Map<String, String> options,
  ) {
    final custom = _custom.contains(controller);
    final speed = controller == _rate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        _row(
          title,
          PetalPicker<String>(
            title: title,
            value: custom ? '' : controller.text,
            options: {...options, '': 'Custom'},
            onChanged: (value) => _change(() {
              if (value.isEmpty) {
                _custom.add(controller);
              } else {
                _custom.remove(controller);
                controller.text = value;
              }
            }),
          ),
        ),
        if (custom)
          Semantics(
            label: 'Custom $title',
            child: PetalTextField(
              controller: controller,
              keyboardType: speed
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : TextInputType.text,
              placeholder: Text(
                speed ? 'Speed from 0.25 to 3' : 'Language code, e.g. pt-BR',
              ),
              onChanged: _edited,
            ),
          ),
      ],
    );
  }

  Widget _stepDelay(int direction) {
    final label = direction < 0
        ? 'Show subtitles 0.1 seconds earlier'
        : 'Show subtitles 0.1 seconds later';
    return Semantics(
      label: label,
      child: PetalIconButton(
        icon: Icon(direction < 0 ? LucideIcons.minus : LucideIcons.plus),
        onPressed: () => _change(() {
          final parsed = double.tryParse(_delay.text);
          final value = parsed != null && parsed.isFinite ? parsed : 0.0;
          final next = (value + direction * .1).clamp(-60.0, 60.0);
          _delay.text = _number(double.parse(next.toStringAsFixed(3)));
        }),
      ),
    );
  }

  Widget _slider(
    String title,
    double value,
    double min,
    double max,
    int divisions,
    ValueChanged<double> onChanged,
  ) => Column(
    children: [
      Row(
        children: [
          Expanded(child: Text(title)),
          Text(
            _number(value),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
      glass.GlassSlider(
        label: title,
        min: min,
        max: max,
        divisions: divisions,
        value: value,
        useOwnLayer: true,
        activeColor: Theme.of(context).colorScheme.primary,
        onChanged: (v) => _change(() => onChanged(v)),
      ),
    ],
  );

  Widget _heading(String title) => Text(
    title,
    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
  );

  Widget _playback() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      _heading('Playback preferences'),
      Text(
        'For the built-in player, including downloads.',
        style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.mutedForeground),
      ),
      _preset('Audio language', _audio, _languages),
      _preset('Playback speed', _rate, _speeds),
      const Divider(),
      _row(
        'Subtitles enabled',
        PetalSwitch(
          value: _enabled,
          onChanged: (v) => _change(() => _enabled = v),
        ),
      ),
      _preset('Subtitle language', _subtitle, _languages),
      const Text('Subtitle delay (seconds)'),
      Row(
        children: [
          _stepDelay(-1),
          Expanded(
            child: Semantics(
              label: 'Subtitle delay in seconds',
              child: PetalTextField(
                controller: _delay,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                onChanged: _edited,
              ),
            ),
          ),
          _stepDelay(1),
        ],
      ),
      Text(
        'Negative values show subtitles earlier. Positive values show them later.',
        style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.mutedForeground),
      ),
      const Divider(),
      _row('Source selection', PetalPicker<SourceMode>(
        title: 'Source selection', value: _source,
        options: const {SourceMode.automatic: 'Automatic', SourceMode.best: 'Best quality', SourceMode.saver: 'Data saver'},
        onChanged: (value) => _change(() => _source = value),
      )),
      _row('Prefer downloads', PetalSwitch(value: _preferDownloads,
        onChanged: (value) => _change(() => _preferDownloads = value))),
      _row('Recover interrupted streams', PetalSwitch(value: _autoRecover,
        onChanged: (value) => _change(() => _autoRecover = value))),
      if (SeekPreview.supported)
        _row('Preview pictures on the seek bar', PetalSwitch(value: _seekPreviews,
          onChanged: (value) => _change(() => _seekPreviews = value))),
        _row('Show subtitles briefly after skipping back', PetalSwitch(value: _skipBackSubtitles,
          onChanged: (value) => _change(() => _skipBackSubtitles = value))),
      _row('Autoplay next episode', PetalPicker<int>(
        title: 'Autoplay next episode', value: _countdown,
        options: {for (final s in PlaybackPreferences.countdowns) s: s == 0 ? 'Off' : '$s seconds'},
        onChanged: (value) => _change(() => _countdown = value),
      )),
      _row('Intros, recaps and credits', PetalPicker<ChapterMode>(
        title: 'Labeled chapters', value: _chapters,
        options: const {ChapterMode.ask: 'Ask', ChapterMode.skip: 'Auto skip', ChapterMode.off: 'Never'},
        onChanged: (value) => _change(() => _chapters = value),
      )),
    ],
  );

  Widget _appearance() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      _heading('Subtitle style'),
      Container(
        height: 120,
        alignment: Alignment.bottomCenter,
        padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + _bottom / 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF576278), Color(0xFF202335)],
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Preview',
            style: TextStyle(
              fontSize: _size,
              color: Colors.white,
              shadows: [
                for (final o in const [
                  Offset(-1, -1),
                  Offset(-1, 1),
                  Offset(1, -1),
                  Offset(1, 1),
                ])
                  Shadow(color: const Color(0xFF000000), offset: o * _outline),
              ],
              backgroundColor: _background
                  ? const Color(0xAA000000)
                  : const Color(0x00000000),
            ),
          ),
        ),
      ),
      _slider('Text size', _size, 12, 64, 52, (v) => _size = v),
      _slider('Outline', _outline, 0, 6, 12, (v) => _outline = v),
      _slider('Bottom offset', _bottom, 0, 240, 240, (v) => _bottom = v),
      _row(
        'Subtitle background',
        PetalSwitch(
          value: _background,
          onChanged: (v) => _change(() => _background = v),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Center(child: PetalActivityIndicator());
    return PetalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          LayoutBuilder(
            builder: (_, constraints) {
              if (constraints.maxWidth < 680) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [_playback(), const Divider(), _appearance()],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 32,
                children: [
                  Expanded(child: _playback()),
                  Expanded(child: _appearance()),
                ],
              );
            },
          ),
          PetalButton.primary(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save playback preferences'),
          ),
          if (_message != null)
            Semantics(key: _feedback, liveRegion: true, child: Text(_message!)),
        ],
      ),
    );
  }
}
