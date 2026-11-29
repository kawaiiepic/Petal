import 'package:media_kit/media_kit.dart';
import 'package:petal/api/playback_preferences.dart';
import 'package:petal/models/subtitle_transcript.dart';
import 'package:petal/pages/player/overlay/player_glass_panel.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class SubtitleTranscriptPanel extends StatefulWidget {
  const SubtitleTranscriptPanel({super.key, required this.player, required this.cues});
  final Player player;
  final List<SubtitleCue> cues;

  @override
  State<SubtitleTranscriptPanel> createState() => _SubtitleTranscriptPanelState();
}

class _SubtitleTranscriptPanelState extends State<SubtitleTranscriptPanel> {
  String _query = '';
  String _time(Duration duration) {
    final seconds = duration.inSeconds.clamp(0, 359999).toInt();
    final h = seconds ~/ 3600;
    final m = ((seconds ~/ 60) % 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return h == 0 ? '$m:$s' : '$h:$m:$s';
  }

  Duration _adjusted(Duration value) {
    final adjusted = value + Duration(milliseconds: (PlaybackPreferences.instance.subtitleDelay * 1000).round());
    return adjusted < Duration.zero ? Duration.zero : adjusted;
  }

  @override
  Widget build(BuildContext context) {
    final matches = widget.cues.where((cue) => cue.text.toLowerCase().contains(_query.toLowerCase())).toList();
    final colors = Theme.of(context).colorScheme;
    return Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
      PetalTextField(placeholder: const Text('Search transcript'),
        onChanged: (value) => setState(() => _query = value)),
      if (matches.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No matching lines.'))
      else SizedBox(height: (MediaQuery.sizeOf(context).height * .37).clamp(80.0, 340.0).toDouble(),
        child: StreamBuilder<Duration>(stream: widget.player.stream.position,
          initialData: widget.player.state.position,
          builder: (context, snapshot) {
            final position = snapshot.data ?? Duration.zero;
            return ListView.builder(itemCount: matches.length, itemBuilder: (context, i) {
              final cue = matches[i];
              final start = _adjusted(cue.start);
              final active = position >= start && position < _adjusted(cue.end);
              return GestureDetector(behavior: HitTestBehavior.opaque, onTap: () {
                widget.player.seek(start);
                closePlayerPanel(context);
              }, child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                decoration: BoxDecoration(color: active ? colors.primary.withValues(alpha: .18) : null,
                  borderRadius: BorderRadius.circular(9)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
                  SizedBox(width: 62, child: Text(_time(start), style: TextStyle(color: active ? colors.primary : colors.mutedForeground, fontSize: 12))),
                  Expanded(child: Text(cue.text)),
                ])));
            });
          })),
    ]);
  }
}
