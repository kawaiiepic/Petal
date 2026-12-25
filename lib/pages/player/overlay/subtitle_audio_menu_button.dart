import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/api/builtin_addons.dart';
import 'package:petal/pages/player/overlay/player_glass_panel.dart';
import 'package:petal/api/playback_preferences.dart';
import 'package:petal/api/open_subtitles_api.dart';
import 'package:petal/models/subtitle_transcript.dart';
import 'package:petal/pages/player/overlay/subtitle_transcript_panel.dart';
import 'package:petal/utils/app_notifications.dart';
import 'package:media_kit/media_kit.dart';
import 'package:petal/pages/player/overlay/control_button.dart';
import 'package:petal/theme/app_typography.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class SubtitleAudioMenuButton extends StatelessWidget {
  final Player player;
  final VoidCallback onChanged;
  final ValueChanged<AudioTrack>? onAudioSelected;
  final bool showPreferences;
  final ValueChanged<SubtitleTrack>? onSubtitleSelected;
  final int mediaId;
  final int? season;
  final int? episode;
  const SubtitleAudioMenuButton({
    super.key,
    required this.player,
    required this.onChanged,
    this.mediaId = 0,
    this.season,
    this.episode,
    this.onAudioSelected,
    this.showPreferences = false,
    this.onSubtitleSelected,
  });

  Future<void> _searchOnline(BuildContext context, Offset anchor) async {
    final media = player.state.playlist.medias;
    final index = player.state.playlist.index;
    if (index < 0 || index >= media.length) return;
    final uri = media[index].uri;
    bool stillPlaying() {
      final current = player.state.playlist;
      return context.mounted && current.index >= 0 &&
        current.index < current.medias.length && current.medias[current.index].uri == uri;
    }
    bool allLanguages = false;
    OnlineSubtitle? selected;
    do {
      final language = allLanguages ? null : PlaybackPreferences.instance.subtitleLanguage;
      final request = OpenSubtitlesApi.search(mediaId: mediaId,
        season: season, episode: episode, language: language);
      bool searchAll = false;
      selected = await showPlayerGlassPanel<OnlineSubtitle>(context,
        title: 'OpenSubtitles', anchor: anchor,
        builder: (panelContext) => FutureBuilder<List<OnlineSubtitle>>(
          future: request,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: Padding(padding: EdgeInsets.all(24),
                child: PetalActivityIndicator()));
            }
            return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (snapshot.hasError)
                  Padding(padding: const EdgeInsets.all(12),
                    child: Text(OpenSubtitlesApi.errorMessage(snapshot.error!)))
                else if (snapshot.data?.isEmpty ?? true)
                  const Padding(padding: EdgeInsets.all(12), child: Text('No matching subtitles found.'))
                else
                  for (final result in snapshot.data!)
                    GestureDetector(behavior: HitTestBehavior.opaque,
                      onTap: () => closePlayerPanel(panelContext, result),
                      child: Padding(padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                        child: Row(children: [
                          const Icon(LucideIcons.download, size: 18),
                          const SizedBox(width: 10),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(result.release, maxLines: 2, overflow: TextOverflow.ellipsis),
                            Text('${result.language.toUpperCase()}${result.hearingImpaired ? ' · SDH' : ''}',
                              style: const TextStyle(fontSize: 12)),
                          ])),
                        ]))),
                if (!allLanguages)
                  GestureDetector(behavior: HitTestBehavior.opaque,
                    onTap: () { searchAll = true; closePlayerPanel(panelContext); },
                    child: const Padding(padding: EdgeInsets.all(12), child: Text('Search all languages'))),
              ]);
          },
        ));
      if (!stillPlaying()) return;
      if (!searchAll) break;
      allLanguages = true;
    } while (true);
    final result = selected;
    if (result == null || !stillPlaying()) return;
    try {
      final data = await OpenSubtitlesApi.download(result);
      if (!stillPlaying()) return;
      final track = SubtitleTrack.data(
        data,
        title: 'OpenSubtitles · ${result.release}',
        language: result.language,
      );
      onSubtitleSelected?.call(track);
      if (!showPreferences) await PlaybackPreferences.instance.update(subtitle: track.language, enabled: true);
      if (!stillPlaying()) return;
      await player.setSubtitleTrack(track);
      if (stillPlaying()) onChanged();
    } catch (error) {
      if (stillPlaying()) AppNotifications.sendNotification(
        const Text('OpenSubtitles'), Text(OpenSubtitlesApi.errorMessage(error)));
    }
  }


  Future<void> _showTranscript(BuildContext context, Offset anchor) async {
    final track = player.state.track.subtitle;
    // The full contents of embedded subtitle tracks are not exposed by media_kit.
    // External data tracks (including downloaded OpenSubtitles SRTs) are available.
    final cues = track.data ? parseSubtitleTranscript(track.id) : <SubtitleCue>[];
    await showPlayerGlassPanel<void>(context, title: 'Subtitle transcript', anchor: anchor,
      builder: (_) => cues.isEmpty
        ? const Padding(padding: EdgeInsets.all(12),
            child: Text('A full transcript is available for downloaded text subtitles. Choose Find on OpenSubtitles to load one. Embedded tracks are not supported yet.'))
        : SubtitleTranscriptPanel(player: player, cues: cues));
  }

  Future<void> _open(BuildContext context) async {
    final anchor = playerMenuAnchor(context);
    final transcriptEnabled = await BuiltinAddon.transcript.enabled();
    final subtitlesEnabled = await BuiltinAddon.openSubtitles.enabled();
    if (!context.mounted) return;
    bool? subtitles;
    bool transcript = false;
    await showPlayerMenu(
      context, anchor: anchor, title: 'Audio & subtitles',
      actions: [
        PlayerMenuAction(
          label: 'Subtitles · ${player.state.track.subtitle.id == 'no' ? 'Off' : player.state.track.subtitle.language ?? 'Auto'}',
          icon: const Icon(LucideIcons.typeOutline), onPressed: () => subtitles = true),
        if (transcriptEnabled) PlayerMenuAction(label: 'Subtitle transcript', icon: const Icon(LucideIcons.fileText),
          onPressed: () => transcript = true),
        PlayerMenuAction(
          label: 'Audio · ${player.state.track.audio.language ?? 'Auto'}',
          icon: const Icon(LucideIcons.volume2), onPressed: () => subtitles = false),
      ],
    );
    if (!context.mounted) return;
    if (transcript) { await _showTranscript(context, anchor); return; }
    if (subtitles == null) return;
    if (subtitles!) {
      SubtitleTrack? selected;
      bool online = false, local = false;
      final playlist = player.state.playlist;
      final current = player.state.track.subtitle.id;
      await showPlayerMenu(
        context, anchor: anchor, title: 'Subtitles',
        actions: [
          PlayerMenuAction(label: 'Off',
            icon: current == 'no' ? const Icon(LucideIcons.check) : null,
            onPressed: () => selected = SubtitleTrack.no()),
          PlayerMenuAction(label: 'Open subtitle file', icon: const Icon(LucideIcons.fileText), onPressed: () => local = true),
          if (mediaId > 0 && subtitlesEnabled) PlayerMenuAction(label: 'Find on OpenSubtitles',
            icon: const Icon(LucideIcons.search), onPressed: () => online = true),
          for (final track in player.state.tracks.subtitle.where((t) => t.id != 'auto' && t.id != 'no'))
            PlayerMenuAction(label: track.title ?? track.language ?? track.id,
              icon: current == track.id ? const Icon(LucideIcons.check) : null,
              onPressed: () => selected = track),
        ],
      );
      if (!context.mounted) return;
      if (online) { await _searchOnline(context, anchor); return; }
      if (local) {
        try {
          final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['srt','vtt','ass','ssa']);
          if (file == null) return;
          final bytes = BytesBuilder(copy: false);
          await for (final chunk in file.readAsByteStream()) {
            if (bytes.length + chunk.length > 8 * 1024 * 1024) throw const FormatException();
            bytes.add(chunk);
          }
          final text = utf8.decode(bytes.takeBytes());
          if (text.trim().isEmpty || text.contains('\u0000')) throw const FormatException();
          selected = SubtitleTrack.data(text, title: file.name);
        } catch (_) {
          if (context.mounted) showToast(context: context, builder: (_, _) => const Text('Choose a UTF-8 subtitle file under 8 MB.'));
          return;
        }
      }
      final track = selected;
      if (!context.mounted || track == null || player.state.playlist != playlist) return;
      onSubtitleSelected?.call(track);
      if (!showPreferences) await PlaybackPreferences.instance.update(subtitle: track.language, enabled: track.id != 'no');
      if (!context.mounted || player.state.playlist != playlist) return;
      try { await player.setSubtitleTrack(track); } catch (_) {
        if (context.mounted) showToast(context: context, builder: (_, _) => const Text('Could not load subtitles.'));
      }
    } else {
      AudioTrack? selected;
      final current = player.state.track.audio.id;
      await showPlayerMenu(
        context, anchor: anchor, title: 'Audio track',
        actions: [
          PlayerMenuAction(label: 'Automatic',
            icon: current == 'auto' ? const Icon(LucideIcons.check) : null,
            onPressed: () => selected = AudioTrack.auto()),
          for (final track in player.state.tracks.audio.where((t) => t.id != 'auto' && t.id != 'no'))
            PlayerMenuAction(label: track.title ?? track.language ?? track.id,
              icon: current == track.id ? const Icon(LucideIcons.check) : null,
              onPressed: () => selected = track),
        ],
      );
      final track = selected;
      if (!context.mounted || track == null) return;
      onAudioSelected?.call(track);
      if (!showPreferences) await PlaybackPreferences.instance.update(audio: track.language);
      if (!context.mounted) return;
      await player.setAudioTrack(track);
    }
    if (context.mounted) onChanged();
  }

  @override
  Widget build(BuildContext context) => ControlButton(
    label: 'Audio and subtitles',
    onTap: () => _open(context),
    icon: Icon(LucideIcons.typeOutline, size: AppTypography.normalIconSize),
  );
}
