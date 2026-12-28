import 'package:petal/pages/player/overlay/player_glass_panel.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter/services.dart';
import 'package:petal/pages/player/overlay/player_info_tab.dart';
import 'package:petal/theme/app_theme.dart';
import 'package:petal/utils/track_language.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/api/playback_preferences.dart';
import 'package:petal/api/intro_database.dart';
import 'package:petal/api/system_media.dart';
import 'package:petal/api/episode_sources.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/models/downloads/download_status.dart';
import 'package:petal/pages/player/overlay/chapter_skip.dart';
import 'package:petal/api/playback_volume_store.dart';
import 'package:petal/pages/player/playback_scope.dart';

import 'dart:math' as math;

import 'package:petal/pages/player/overlay/player_debug_overlay.dart';

import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/models/episode.dart';
import 'package:petal/models/tmdb/tmdb_episode.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/pages/player/overlay/control_button.dart';
import 'package:petal/pages/player/overlay/episode_drawer.dart';
import 'package:petal/pages/player/overlay/next_up_card.dart';
import 'package:petal/pages/player/overlay/play_pause_button.dart';
import 'package:petal/pages/player/overlay/player_settings_menu_button.dart';
import 'package:petal/pages/player/overlay/position_display.dart';
import 'package:petal/pages/player/overlay/scrub_frame_view.dart';
import 'package:petal/pages/player/overlay/seek_slider.dart';
import 'package:petal/pages/player/overlay/timed_comments_overlay.dart';
import 'package:petal/pages/player/overlay/subtitle_audio_menu_button.dart';
import 'package:petal/pages/player/overlay/volume_button.dart';
import 'package:petal/pages/splash_screen.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

Widget videoControls(VideoState state) {
  return PlayerControls(state: state);
}

class PlayerControls extends StatefulWidget {
  final VideoState state;

  final ValueChanged<BuildContext>? onParty;
  final bool partyActive;
  final ValueNotifier<int>? autoplays;
  final bool audioUnavailable;
  final ValueChanged<AudioTrack>? onAudioSelected;
  final bool showPreferences;
  final ValueChanged<SubtitleTrack>? onSubtitleSelected;

  const PlayerControls({
    super.key,
    required this.state,
    this.onParty,
    this.partyActive = false,
    this.autoplays,
    this.audioUnavailable = false,
    this.onAudioSelected,
    this.showPreferences = false,
    this.onSubtitleSelected,
  });

  @override
  State<StatefulWidget> createState() => _PlayerControlsState();
}

class _PlayerControlsState extends State<PlayerControls> {
  bool _showControls = true;
  bool _showDebug = false;
  final _timedCommentsKey = GlobalKey<TimedCommentsOverlayState>();
  final _commentMarkers = ValueNotifier<List<Duration>>(const []);
  final _scrubFrame = ValueNotifier<Uint8List?>(null);
  bool _fullscreen = false;
  static const _stillWatchingAfter = 3;
  late final _autoplays = widget.autoplays ?? ValueNotifier<int>(0);
  void _interacted() => _autoplays.value = 0;
  bool _openingNext = false;
  late bool _isShow;
  late Future<(TmdbShow, TmdbEpisode)> _showData;
  late Future<TmdbMovie> _movie;
  Timer? _hideTimer;

  double _doubleTapX = 0;
  final _seekSeconds = ValueNotifier<int>(0);
  Timer? _seekTimer;
  late Future<TmdbEpisode?> _nextUpEpisode;

  Map<String, dynamic>? extras;
  late Player player;

  late int mediaId;
  late Episode episode;
  bool init = false;
  bool _offline = false;
  StreamSubscription? _playlistSub;
  StreamSubscription<bool>? _playingSub;
  final _activePointers = <int>{};

  void _releasePointer(PointerEvent event) {
    _activePointers.remove(event.pointer);
    _startHideTimer();
  }

  void _seekBy(int seconds) {
    final state = player.state;
    if (state.duration <= Duration.zero) return;
    final target = state.position + Duration(seconds: seconds);
    player.seek(Duration(microseconds: target.inMicroseconds
        .clamp(0, state.duration.inMicroseconds)));

    if (seconds < 0) _showSkippedSubtitles();

    // Only the two seek buttons need to rebuild during a burst of skips.
    final previous = _seekSeconds.value;
    _seekSeconds.value = previous.sign == seconds.sign ? previous + seconds : seconds;
    _seekTimer?.cancel();
    _seekTimer = Timer(const Duration(milliseconds: 700), () => _seekSeconds.value = 0);
    _onMouseMove();
  }

  Timer? _replaySubtitles;

  /// Shows subtitles for a moment after skipping back over missed dialogue,
  /// without changing the viewer's saved choice.
  void _showSkippedSubtitles() {
    final prefs = PlaybackPreferences.instance;
    if (!prefs.skipBackSubtitles) return;
    if (_replaySubtitles == null) {
      if (player.state.track.subtitle.id != 'no') return;
      final tracks = player.state.tracks.subtitle
          .where((track) => track.id != 'no' && track.id != 'auto');
      final track = tracks.where((track) => TrackLanguage.matches(
              track.language, track.title, prefs.subtitleLanguage)).firstOrNull ??
          tracks.firstOrNull;
      if (track == null) return;
      player.setSubtitleTrack(track);
    }
    _replaySubtitles?.cancel();
    _replaySubtitles = Timer(const Duration(seconds: 10), () {
      _replaySubtitles = null;
      player.setSubtitleTrack(SubtitleTrack.no()).catchError((Object _) {});
    });
  }

  /// A deliberate choice replaces the temporary subtitles.
  void _keepSubtitles() {
    _replaySubtitles?.cancel();
    _replaySubtitles = null;
  }

  void _subtitleSelected(SubtitleTrack track) {
    _keepSubtitles();
    widget.onSubtitleSelected?.call(track);
  }

  Future<TmdbEpisode?> _localNext() async {
    final next = Episode(seasonNumber: episode.seasonNumber, episodeNumber: episode.episodeNumber + 1);
    final file = await EpisodeSources.local(mediaId, next);
    if (file == null) return null;
    return TmdbEpisode.fromJson({'id': 0, 'season_number': next.seasonNumber,
      'episode_number': next.episodeNumber, 'name': file.download?.episodeTitle ?? 'Downloaded episode'});
  }

  Widget _downloadStep(int step) {
    final target = Episode(seasonNumber: episode.seasonNumber, episodeNumber: episode.episodeNumber + step);
    final entry = DownloadManager.find(tmdbId: mediaId, season: target.seasonNumber, episode: target.episodeNumber);
    if (entry?.status != DownloadStatus.done) return const SizedBox.shrink();
    return ControlButton(label: step < 0 ? 'Previous episode' : 'Next episode',
      onTap: () => PlaybackScope.maybeOf(context)?.playEpisode(target),
      icon: Icon(step < 0 ? LucideIcons.skipBack : LucideIcons.skipForward, size: 20));
  }

  void _downloads(BuildContext anchor) {
    final session = PlaybackScope.maybeOf(context);
    showPlayerMenu(anchor, anchor: playerMenuAnchor(anchor), title: 'Downloaded episodes', actions: [
      for (final entry in EpisodeSources.episodes(mediaId)) PlayerMenuAction(
        label: entry.episodeLabel!,
        icon: entry.season == episode.seasonNumber && entry.episode == episode.episodeNumber ? const Icon(LucideIcons.check) : null,
        onPressed: () {
          if (mounted && entry.tmdbId == mediaId && _offline && (entry.season != episode.seasonNumber || entry.episode != episode.episodeNumber)) {
            session?.playEpisode(Episode(seasonNumber: entry.season!, episodeNumber: entry.episode!));
          }
        }),
    ]);
  }

  void _systemNext() {
    if (!mounted) return;
    _interacted();
    _playNextEpisode();
  }

  void _playNextEpisode() async {
    if (widget.partyActive || _openingNext) return;
    final request = _nextUpEpisode;
    final currentMedia = mediaId;
    final currentSeason = episode.seasonNumber;
    final currentEpisode = episode.episodeNumber;
    _openingNext = true;
    try {
      final next = await request;
      if (!mounted ||
          widget.partyActive || !identical(request, _nextUpEpisode) || next == null ||
          currentMedia != mediaId ||
          currentSeason != episode.seasonNumber ||
          currentEpisode != episode.episodeNumber)
        return;
      final session = PlaybackScope.maybeOf(context);
      if (session == null) return;
      await session.playEpisode(
        Episode(
          seasonNumber: next.seasonNumber,
          episodeNumber: next.episodeNumber,
        ),
      );
    } catch (_) {
      if (mounted)
        showToast(
          context: context,
          builder: (_, _) =>
              const Text('Could not load the next episode. Try again.'),
          location: ToastLocation.bottomLeft,
        );
    } finally {
      _openingNext = false;
    }
  }

  @override
  void initState() {
    super.initState();
    PlaybackPreferences.instance.addListener(_preferencesChanged);
    player = widget.state.widget.controller.player;
    _playingSub = player.stream.playing.listen((playing) {
      if (!mounted) return;
      if (!playing && !_showControls) setState(() => _showControls = true);
      _startHideTimer();
    });
    _startHideTimer();

    final currentPlaylist = player.state.playlist;
    if (currentPlaylist.medias.isNotEmpty) {
      _onPlaylistExtras(currentPlaylist.medias[currentPlaylist.index].extras);
    }

    _playlistSub = player.stream.playlist.listen((playlist) {
      if (playlist.medias.isNotEmpty) {
        _onPlaylistExtras(playlist.medias[playlist.index].extras);
        if (mounted) setState(() {});
      }
    });
  }

  void _onPlaylistExtras(Map<String, dynamic>? newExtras) {
    final oldMedia = extras?['mediaId'];
    final oldEpisode = extras?['episode'];
    final newEpisode = newExtras?['episode'];
    if (oldMedia != newExtras?['mediaId'] ||
        (oldEpisode is Episode ? oldEpisode.seasonNumber : null) != (newEpisode is Episode ? newEpisode.seasonNumber : null) ||
        (oldEpisode is Episode ? oldEpisode.episodeNumber : null) != (newEpisode is Episode ? newEpisode.episodeNumber : null) ||
        extras?['offline'] != newExtras?['offline']) {
      _commentMarkers.value = const [];
      // The next video starts from the viewer's own subtitle setting.
      _keepSubtitles();
    }
    extras = newExtras;
    _isShow = extras?["episode"] != null;
    SystemMedia.instance.next = _isShow && !widget.partyActive ? _systemNext : null;
    mediaId = extras?["mediaId"] ?? 0;
    init = true;
    _offline = extras?['offline'] == true;
    if (_offline) {
      if (_isShow) episode = extras!['episode'];
      _nextUpEpisode = _isShow ? _localNext() : Future.value(null);
      return;
    }

    if (_isShow) {
      episode = extras!["episode"];
      _showData = (
        TMDB.tvShow(mediaId),
        TMDB.tvEpisode(mediaId, episode.seasonNumber, episode.episodeNumber),
      ).wait;
      _nextUpEpisode = nextUpEpisode();
    } else {
      _movie = TMDB.movie(mediaId);
    }
  }

  bool _isFullscreen() {
    try {
      return widget.state.isFullscreen();
    } catch (_) {
      return _fullscreen;
    }
  }

  Future<void> _toggleFullscreen() async {
    try {
      final next = !_isFullscreen();
      await widget.state.toggleFullscreen();
      if (mounted) setState(() => _fullscreen = next);
    } catch (_) {
      if (mounted)
        showToast(
          context: context,
          builder: (_, _) => const Text('Fullscreen is unavailable.'),
        );
    }
  }

  Future<void> _keyboardVolume(double value) async {
    final volume = value.clamp(0.0, 100.0);
    PlaybackVolumeStore.instance.save(volume).catchError((Object _) {});
    await player.setVolume(volume);
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent)
      return KeyEventResult.ignored;
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused?.findAncestorWidgetOfExactType<EditableText>() != null)
      return KeyEventResult.ignored;
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed)
      return KeyEventResult.ignored;
    final key = switch (event.logicalKey) {
      LogicalKeyboardKey.gameButtonA || LogicalKeyboardKey.gameButtonStart || LogicalKeyboardKey.mediaPlayPause => LogicalKeyboardKey.space,
      LogicalKeyboardKey.mediaPlay when !player.state.playing => LogicalKeyboardKey.space,
      LogicalKeyboardKey.mediaPause || LogicalKeyboardKey.mediaStop when player.state.playing => LogicalKeyboardKey.space,
      LogicalKeyboardKey.gameButtonLeft1 => LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.gameButtonRight1 => LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.gameButtonX => LogicalKeyboardKey.keyS,
      LogicalKeyboardKey.gameButtonY => LogicalKeyboardKey.keyF,
      LogicalKeyboardKey.gameButtonB => LogicalKeyboardKey.escape,
      _ => event.logicalKey,
    };
    if (event is KeyRepeatEvent &&
        (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyK ||
         key == LogicalKeyboardKey.keyM || key == LogicalKeyboardKey.keyF ||
         key == LogicalKeyboardKey.keyS || key == LogicalKeyboardKey.escape)) {
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.mediaTrackNext && _isShow && event is KeyDownEvent) {
      _playNextEpisode();
    } else if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyK) {
      player.playOrPause();
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.keyJ) {
      _seekBy(-10);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.keyL) {
      _seekBy(10);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _keyboardVolume(player.state.volume + 5);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _keyboardVolume(player.state.volume - 5);
    } else if (key == LogicalKeyboardKey.keyM) {
      _keyboardVolume(
        player.state.volume == 0
            ? PlaybackVolumeStore.instance.audibleVolume
            : 0,
      );
    } else if (key == LogicalKeyboardKey.keyF) {
      _toggleFullscreen();
    } else if (key == LogicalKeyboardKey.escape) {
      if (_isFullscreen()) {
        _toggleFullscreen();
      } else if (_showDebug) {
        _toggleDebug();
      }
    } else if (key == LogicalKeyboardKey.keyS) {
      _keepSubtitles();
      final p = PlaybackPreferences.instance;
      if (widget.showPreferences) {
        final track = player.state.track.subtitle.id == 'no' ? SubtitleTrack.auto() : SubtitleTrack.no();
        widget.onSubtitleSelected?.call(track);
        player.setSubtitleTrack(track);
      } else {
        p.update(enabled: !p.subtitles).catchError((Object _) {});
        player.setSubtitleTrack(p.subtitles ? SubtitleTrack.auto() : SubtitleTrack.no());
      }
    } else if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd ||
        key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      final direction =
          key == LogicalKeyboardKey.minus ||
              key == LogicalKeyboardKey.numpadSubtract
          ? -1
          : 1;
      final rate = (player.state.rate + .25 * direction).clamp(.25, 3.0);
      PlaybackPreferences.instance.update(rate: rate).catchError((Object _) {});
      player.setRate(rate);
    } else if (key == LogicalKeyboardKey.bracketLeft ||
        key == LogicalKeyboardKey.bracketRight) {
      final p = PlaybackPreferences.instance;
      p
          .update(
            delay:
                p.subtitleDelay +
                (key == LogicalKeyboardKey.bracketRight ? .1 : -.1),
          )
          .catchError((Object _) {});
      p.apply(player).catchError((Object _) {});
    } else {
      return KeyEventResult.ignored;
    }
    _onMouseMove();
    return KeyEventResult.handled;
  }

  void _toggleDebug() {
    setState(() {
      _showDebug = !_showDebug;
      _showControls = true;
    });
    _startHideTimer();
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    if (_showDebug || !player.state.playing || _activePointers.isNotEmpty) return;
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => _showControls = false);
      }
    });
  }

  void _onMouseMove({bool toggle = false}) {
    if (_showDebug) return;
    if (!_showControls) {
      setState(() => _showControls = true);
      _startHideTimer();
    } else if (toggle) {
      setState(() => _showControls = false);
      _hideTimer?.cancel();
    } else {
      _startHideTimer();
    }
  }

  Future<TmdbEpisode?> nextUpEpisode() async {
    if (_offline) return null;
    TmdbShow show = (await _showData).$1;
    TmdbEpisode? nextEp;
    var realSeason = show.seasons.firstWhere(
      (s) => s.seasonNumber == episode.seasonNumber,
    );
    if (realSeason.episodeCount <= episode.episodeNumber) {
      if (!show.seasons.any((s) => s.seasonNumber == episode.seasonNumber + 1)) {
        return null;
      }
      nextEp = await TMDB.tvEpisode(mediaId, episode.seasonNumber + 1, 1);
    } else {
      nextEp = await TMDB.tvEpisode(
        mediaId,
        episode.seasonNumber,
        episode.episodeNumber + 1,
      );
    }

    final airDate = nextEp.airDate;
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);

    if (airDate != null && !airDate.isAfter(todayOnly)) {
      return nextEp;
    }

    return null;
  }

  @override
  void dispose() {
    PlaybackPreferences.instance.removeListener(_preferencesChanged);
    if (SystemMedia.instance.next == _systemNext) SystemMedia.instance.next = null;
    if (_replaySubtitles != null) {
      _keepSubtitles();
      player.setSubtitleTrack(SubtitleTrack.no()).catchError((Object _) {});
    }
    _seekTimer?.cancel();
    _seekSeconds.dispose();
    _hideTimer?.cancel();
    _playlistSub?.cancel();
    _playingSub?.cancel();
    _commentMarkers.dispose();
    _scrubFrame.dispose();
    if (widget.autoplays == null) _autoplays.dispose();
    super.dispose();
  }

  bool _narrow = false;
  bool _tabs = false;

  /// Room the bottom bar takes, for subtitles and cards placed above it.
  double get _controlsHeight => _tabs || _narrow ? 190 : 136;

  double? _subtitleBottom;

  /// Keep subtitles above the bottom bar while it is visible. Each Video
  /// (inline or fullscreen) has its own controls and subtitle view.
  void _syncSubtitles() {
    final preferred = PlaybackPreferences.instance.subtitleBottom;
    final bottom = _showControls ? math.max(preferred, _controlsHeight) : preferred;
    if (bottom == _subtitleBottom) return;
    _subtitleBottom = bottom;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || bottom != _subtitleBottom) return;
      widget.state.setSubtitleViewPadding(
        EdgeInsets.fromLTRB(16, 0, 16, bottom),
        duration: const Duration(milliseconds: 200),
      );
    });
  }

  void _preferencesChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    _narrow = size.width < 600;
    _tabs = !_offline && size.height >= 560;
    _syncSubtitles();
    if (!init) {
      return const SplashScreen(status: 'Preparing playback…');
    }

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        _interacted();
        return _handleKey(node, event);
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _interacted(),
        child: GestureDetector(
        behavior: HitTestBehavior.deferToChild,
        onDoubleTapDown: (details) {
          _doubleTapX = details.localPosition.dx;
        },
        onDoubleTap: () {
          if (_showDebug) return;
          final width =
              context.size?.width ?? MediaQuery.of(context).size.width;
          final tapX = _doubleTapX;

          _seekBy(tapX < width / 2 ? -10 : 10);
        },
        onTap: () => _onMouseMove(toggle: true),
        child: MouseRegion(
          onHover: (event) {
            _interacted();
            _onMouseMove();
          },
          onEnter: (_) => _onMouseMove(),
          onExit: (_) {
            if (!_showDebug && player.state.playing && _activePointers.isEmpty) setState(() => _showControls = false);
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final nextBottom = _showControls ? _controlsHeight : 24.0;
              final nextWidth = math.min(
                320.0,
                math.min(
                  math.max(0.0, constraints.maxWidth - 40),
                  math.max(0.0, constraints.maxHeight - nextBottom - 12) *
                      16 /
                      9,
                ),
              );
              return Stack(
                children: [
                  Positioned.fill(child: ScrubFrameView(frame: _scrubFrame)),
                  AnimatedOpacity(
                    opacity: _showControls ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 300),
                    child: TickerMode(
                      enabled: _showControls,
                      child: IgnorePointer(ignoring: !_showControls, child: Listener(
                        onPointerDown: (event) {
                          _activePointers.add(event.pointer);
                          _hideTimer?.cancel();
                        },
                        onPointerCancel: _releasePointer,
                        onPointerUp: _releasePointer,
                        child: _buildControlsBar(),
                      )),
                    ),
                  ),
                  if (!_offline && mediaId > 0)
                    Positioned(
                      top: 32,
                      left: 16,
                      right: 16,
                      child: SafeArea(
                        bottom: false,
                        child: TimedCommentsOverlay(
                          key: _timedCommentsKey,
                          markers: _commentMarkers,
                          player: player,
                          mediaId: mediaId,
                          season: _isShow ? episode.seasonNumber : null,
                          episode: _isShow ? episode.episodeNumber : null,
                        ),
                      ),
                    ),
                  if (_showDebug)
                    Positioned.fill(
                      child: SafeArea(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 56, 12, 96),
                          child: Align(
                            alignment: Alignment.topRight,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 420),
                              child: PlayerDebugOverlay(
                                player: player,
                                onClose: _toggleDebug,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (!widget.partyActive && !_showDebug && PlaybackPreferences.instance.chapterMode != ChapterMode.off)
                    Positioned(left: 20, bottom: nextBottom, child: ChapterSkip(
                      key: ObjectKey(extras), player: player, mode: PlaybackPreferences.instance.chapterMode,
                      lookup: _offline || !_isShow || mediaId <= 0 ? null : () => IntroDatabase.episode(
                        mediaId, episode.seasonNumber, episode.episodeNumber))),
                  if (_isShow && !widget.partyActive)
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 200),
                      right: 20,
                      bottom: nextBottom,
                      width: nextWidth,
                      child: ValueListenableBuilder<int>(
                        valueListenable: _autoplays,
                        builder: (_, count, _) => NextUpCard(
                        player: player,
                        askStillWatching: count >= _stillWatchingAfter,
                        onAutoplay: () {
                          _autoplays.value++;
                          _playNextEpisode();
                        },
                        nextEpisode: _nextUpEpisode,
                        countdownSeconds: PlaybackPreferences.instance.autoplaySeconds,
                        suppressed: _showDebug || nextWidth < 160,
                        playNextEpisode: () {
                          _interacted();
                          _playNextEpisode();
                        },
                      )),
                    ),
                ],
              );
            },
          ),
        ),
      )),
    );
  }

  Widget _titleBlock() {
    Widget title(String name, String? caption) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (caption != null && caption.isNotEmpty)
          Text(caption, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.white.withValues(alpha: .8),
              fontSize: 14, fontWeight: FontWeight.w500)),
        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontSize: 24, height: 1.2, fontWeight: FontWeight.w700)),
        if (widget.audioUnavailable)
          Semantics(
            liveRegion: true,
            child: const Text('Sound unavailable. Check your audio output.',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500)),
          ),
      ],
    );
    if (_offline) return title(extras?['title'] as String? ?? 'Downloaded video',
      extras?['subtitle'] as String?);
    return FutureBuilder(
      future: _isShow ? _showData : _movie,
      builder: (context, snapshot) {
        if (snapshot.hasError) return title(_isShow
            ? 'S${episode.seasonNumber}, E${episode.episodeNumber}' : 'Movie', null);
        if (!snapshot.hasData) return title('Loading title', null);
        if (_isShow) {
          final data = snapshot.data! as (TmdbShow, TmdbEpisode);
          return title(data.$1.name,
            'S${data.$2.seasonNumber}, E${data.$2.episodeNumber} · ${data.$2.name}');
        }
        return title((snapshot.data! as TmdbMovie).title, null);
      },
    );
  }

  Widget _glassTransport({required Widget child}) => glass.GlassContainer(
    useOwnLayer: true,
    shape: const glass.LiquidRoundedRectangle(borderRadius: 22),
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: child),
  );

  Widget _seekButton({required bool backward}) => ValueListenableBuilder<int>(
    valueListenable: _seekSeconds,
    builder: (_, offset, _) => _buildSeekButton(backward, offset),
  );

  Widget _buildSeekButton(bool backward, int offset) {
    final active = backward ? offset < 0 : offset > 0;
    final seconds = offset.abs();
    return AnimatedScale(
      scale: active && !MediaQuery.disableAnimationsOf(context) ? .88 : 1,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      child: ControlButton(
        filled: true,
        diameter: 52,
        label: backward ? 'Seek backward 10 seconds' : 'Seek forward 10 seconds',
        onTap: () => _seekBy(backward ? -10 : 10),
        icon: SizedBox.square(
          dimension: 27,
          child: active
              ? Center(child: Text('${backward ? '−' : '+'}$seconds',
                  style: const TextStyle(color: Colors.white, fontSize: 13,
                    fontWeight: FontWeight.w600)))
              : Icon(backward ? ios.CupertinoIcons.gobackward_10 : ios.CupertinoIcons.goforward_10, size: 27),
        ),
      ),
    );
  }

  Widget _buildControlsBar() {
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(child: DecoratedBox(
          decoration: BoxDecoration(gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            stops: const [0, .28, .5, .72, 1],
            colors: const [Color(0x80000000), Color(0x12000000),
              Colors.transparent, Color(0x30000000), Color(0x80000000)],
          )),
        )),
        Center(child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _seekButton(backward: true),
            const SizedBox(width: 18),
            PlayPauseButton(player: player),
            const SizedBox(width: 18),
            _seekButton(backward: false),
          ],
        )),
        SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [_topBar(), _bottomBar()],
          ),
        ),
      ],
    );
  }

  Widget _topBar() => Row(
    children: [
      ControlButton(label: 'Close player', filled: true, onTap: () => context.pop(),
        icon: const Icon(LucideIcons.x, size: 22)),
      const Spacer(),
      Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
        if (widget.onParty != null)
          Builder(builder: (anchor) => ControlButton(filled: true,
            label: 'Watch party', onTap: () => widget.onParty?.call(anchor),
            icon: Icon(LucideIcons.users, size: 19,
              color: widget.partyActive ? AppTheme.switchOn : Colors.white))),
        if (!_offline && mediaId > 0)
          Tooltip(tooltip: (_) => const Text('Timed comments'),
            child: Builder(builder: (buttonContext) => ControlButton(filled: true,
              label: 'Timed comments', onTap: () => _timedCommentsKey.currentState?.openComposer(anchor: playerMenuAnchor(buttonContext)),
              icon: const Icon(LucideIcons.messageCircle, size: 19)))),
        Tooltip(tooltip: (_) => Text(_showDebug ? 'Hide playback diagnostics' : 'Playback diagnostics'),
          child: ControlButton(filled: true, label: _showDebug ? 'Hide playback diagnostics' : 'Playback diagnostics', onTap: _toggleDebug,
            icon: Icon(LucideIcons.activity, size: 19,
              color: _showDebug ? AppTheme.switchOn : Colors.white))),
        if (!Api.isMobile()) _glassTransport(child: VolumeButton(player: player)),
      ]),
    ],
  );

  /// Title and playback options above the scrubber, times and tabs below it.
  /// Short landscape phones have no room for the tabs, so Episodes joins the
  /// options there. Narrow windows move the options down beside the tabs.
  Widget _bottomBar() {
    final options = _glassTransport(child: Row(mainAxisSize: MainAxisSize.min, children: [
      if (_isShow && !widget.partyActive) ...[
        if (_offline) ...[
          Builder(builder: (anchor) => ControlButton(label: 'Downloaded episodes', onTap: () => _downloads(anchor), icon: const Icon(LucideIcons.list, size: 20))),
          _downloadStep(-1), _downloadStep(1),
        ] else ...[
          if (!_tabs) EpisodeDrawer(showData: _showData, tmdbId: mediaId),
          ControlButton(label: 'Next episode', onTap: _playNextEpisode,
            icon: const Icon(LucideIcons.skipForward, size: 20)),
        ],
      ],
      SubtitleAudioMenuButton(
        key: ValueKey((mediaId, _isShow ? episode.seasonNumber : null,
          _isShow ? episode.episodeNumber : null)),
        player: player, mediaId: _offline ? 0 : mediaId,
        onAudioSelected: widget.onAudioSelected,
        showPreferences: widget.showPreferences,
        onSubtitleSelected: _subtitleSelected,
        season: _isShow ? episode.seasonNumber : null,
        episode: _isShow ? episode.episodeNumber : null,
        onChanged: () => setState(() {})),
      PlayerSettingsMenuButton(player: player),
      ControlButton(label: _isFullscreen() ? 'Exit full screen' : 'Enter full screen', onTap: _toggleFullscreen,
        icon: Icon(_isFullscreen() ? RadixIcons.exitFullScreen : RadixIcons.enterFullScreen, size: 20)),
    ]));
    final tabs = [
      if (_tabs && !_offline) ...[
        PlayerInfoTab(player: player,
          show: _isShow ? _showData : null, movie: _isShow ? null : _movie),
        if (_isShow && !widget.partyActive)
          EpisodeDrawer(showData: _showData, tmdbId: mediaId, asTab: true),
      ],
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 16,
          children: [
            Expanded(child: _titleBlock()),
            if (!_narrow) options,
          ],
        ),
        const SizedBox(height: 4),
        RepaintBoundary(child: SeekSlider(player: player,
          visible: _showControls, commentMarkers: _commentMarkers,
          scrubFrame: _scrubFrame)),
        PositionDisplay(player: player, visible: _showControls),
        if (_narrow || tabs.isNotEmpty) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(spacing: 6, children: [...tabs, if (_narrow) options]),
            ),
          ),
        ],
      ],
    );
  }
}
