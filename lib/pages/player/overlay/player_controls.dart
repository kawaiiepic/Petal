import 'package:petal/pages/player/overlay/player_glass_panel.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:flutter/services.dart';
import 'package:petal/api/playback_preferences.dart';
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
  final bool audioUnavailable;
  final VoidCallback? onAudioSelected;
  final ValueChanged<SubtitleTrack>? onSubtitleSelected;

  const PlayerControls({
    super.key,
    required this.state,
    this.onParty,
    this.partyActive = false,
    this.audioUnavailable = false,
    this.onAudioSelected,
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
  bool _fullscreen = false;
  bool _openingNext = false;
  late bool _isShow;
  late Future<(TmdbShow, TmdbEpisode)> _showData;
  late Future<TmdbMovie> _movie;
  Timer? _hideTimer;

  double _doubleTapX = 0;
  int _leftSeekSeconds = 0;
  int _rightSeekSeconds = 0;
  bool _showLeftSeek = false;
  bool _showRightSeek = false;
  Timer? _leftSeekTimer;
  Timer? _rightSeekTimer;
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

  void _seekBackward() {
    final newPosition =
        widget.state.widget.controller.player.state.position -
        const Duration(seconds: 10);
    player.seek(newPosition < Duration.zero ? Duration.zero : newPosition);

    setState(() {
      _showControls = true;
      _leftSeekSeconds += 10;
      _showLeftSeek = true;
    });

    _startHideTimer();
    _leftSeekTimer?.cancel();
    _leftSeekTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) {
        setState(() {
          _showLeftSeek = false;
          _leftSeekSeconds = 0;
        });
      }
    });
  }

  void _seekForward() {
    final duration = player.state.duration;
    final newPosition = player.state.position + const Duration(seconds: 10);
    player.seek(newPosition > duration ? duration : newPosition);

    setState(() {
      _showControls = true;
      _rightSeekSeconds += 10;
      _showRightSeek = true;
    });

    _startHideTimer();
    _rightSeekTimer?.cancel();
    _rightSeekTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) {
        setState(() {
          _showRightSeek = false;
          _rightSeekSeconds = 0;
        });
      }
    });
  }

  void _playNextEpisode() async {
    if (_offline || widget.partyActive || _openingNext) return;
    final request = _nextUpEpisode;
    final currentMedia = mediaId;
    final currentSeason = episode.seasonNumber;
    final currentEpisode = episode.episodeNumber;
    _openingNext = true;
    try {
      final next = await request;
      if (!mounted ||
          next == null ||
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
    }
    extras = newExtras;
    _isShow = extras?["episode"] != null;
    mediaId = extras?["mediaId"] ?? 0;
    init = true;
    _offline = extras?['offline'] == true;
    if (_offline) {
      if (_isShow) episode = extras!['episode'];
      _nextUpEpisode = Future.value(null);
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
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyK) {
      player.playOrPause();
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.keyJ) {
      _seekBackward();
    } else if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.keyL) {
      _seekForward();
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
      final p = PlaybackPreferences.instance;
      p.update(enabled: !p.subtitles).catchError((Object _) {});
      player.setSubtitleTrack(
        p.subtitles ? SubtitleTrack.auto() : SubtitleTrack.no(),
      );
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
      if (show.seasons.length <= episode.seasonNumber) {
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

    if (airDate?.isBefore(todayOnly) ?? false) {
      return nextEp;
    }

    return null;
  }

  @override
  void dispose() {
    _leftSeekTimer?.cancel();
    _rightSeekTimer?.cancel();
    _hideTimer?.cancel();
    _playlistSub?.cancel();
    _playingSub?.cancel();
    _commentMarkers.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!init) {
      return const SplashScreen(status: 'Preparing playback…');
    }

    return Focus(
      autofocus: true,
      onKeyEvent: _handleKey,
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

          if (tapX < width / 2) {
            _seekBackward();
          } else {
            _seekForward();
          }
        },
        onTap: () => _onMouseMove(toggle: true),
        child: MouseRegion(
          onHover: (event) => _onMouseMove(),
          onEnter: (_) => _onMouseMove(),
          onExit: (_) {
            if (!_showDebug && player.state.playing && _activePointers.isEmpty) setState(() => _showControls = false);
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final nextBottom = _showControls ? 136.0 : 24.0;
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
                  if (_isShow && !_offline && !widget.partyActive)
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 200),
                      right: 20,
                      bottom: nextBottom,
                      width: nextWidth,
                      child: NextUpCard(
                        player: player,
                        nextEpisode: _nextUpEpisode,
                        suppressed: _showDebug || nextWidth < 160,
                        playNextEpisode: _playNextEpisode,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _titleHeader() {
    Widget title(String name, String? subtitle) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
        if (widget.audioUnavailable)
          Semantics(
            liveRegion: true,
            child: const Text('Sound unavailable. Check your audio output.',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500)),
          )
        else if (subtitle != null && subtitle.isNotEmpty)
          Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.white.withValues(alpha: .75), fontSize: 12)),
      ],
    );
    if (_offline) return title(extras?['title'] as String? ?? 'Downloaded video',
      extras?['subtitle'] as String?);
    return FutureBuilder(
      future: _isShow ? _showData : _movie,
      builder: (context, snapshot) {
        if (snapshot.hasError) return title(_isShow
            ? 'S${episode.seasonNumber} · E${episode.episodeNumber}' : 'Movie', null);
        if (!snapshot.hasData) return title('Loading title', null);
        if (_isShow) {
          final data = snapshot.data! as (TmdbShow, TmdbEpisode);
          return title(data.$1.name,
            'S${data.$2.seasonNumber} · E${data.$2.episodeNumber} · ${data.$2.name}');
        }
        return title((snapshot.data! as TmdbMovie).title, null);
      },
    );
  }

  Widget _glassTransport({required Widget child}) => glass.GlassButton.custom(
    useOwnLayer: true,
    style: glass.GlassButtonStyle.filled,
    tintColor: const Color(0x990B0B10),
    shape: const glass.LiquidRoundedRectangle(borderRadius: 28),
    // The surface is visual only; each nested control owns its interaction.
    onTap: () {},
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), child: child),
  );

  Widget _seekButton({required bool backward}) {
    final active = backward ? _showLeftSeek : _showRightSeek;
    final seconds = backward ? _leftSeekSeconds : _rightSeekSeconds;
    return AnimatedScale(
      scale: active && !MediaQuery.disableAnimationsOf(context) ? .88 : 1,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      child: ControlButton(
        filled: true,
        label: backward ? 'Seek backward 10 seconds' : 'Seek forward 10 seconds',
        onTap: backward ? _seekBackward : _seekForward,
        icon: SizedBox.square(
          dimension: 27,
          child: active
              ? Center(child: Text('${backward ? '−' : '+'}$seconds',
                  style: const TextStyle(color: Colors.white, fontSize: 13,
                    fontWeight: FontWeight.w600)))
              : Icon(backward ? LucideIcons.rotateCcw : LucideIcons.rotateCw, size: 27),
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
            colors: const [Color(0xDB000000), Color(0x36000000),
              Color(0x26000000), Color(0x99000000), Color(0xD6000000)],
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
              children: [
                Row(
                  children: [
                    ControlButton(label: 'Close player', filled: true, onTap: () => context.pop(),
                      icon: const Icon(LucideIcons.x, size: 22)),
                    const SizedBox(width: 12),
                    Expanded(child: _titleHeader()),
                    Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                      if (widget.onParty != null)
                        Builder(builder: (anchor) => ControlButton(filled: true,
                          label: 'Watch party', onTap: () => widget.onParty?.call(anchor),
                          icon: Icon(LucideIcons.users, size: 19,
                            color: widget.partyActive ? const Color(0xFFFF80AC) : Colors.white))),
                      if (!_offline && mediaId > 0)
                        Tooltip(tooltip: (_) => const Text('Timed comments'),
                          child: Builder(builder: (buttonContext) => ControlButton(filled: true,
                            label: 'Timed comments', onTap: () => _timedCommentsKey.currentState?.openComposer(anchor: playerMenuAnchor(buttonContext)),
                            icon: const Icon(LucideIcons.messageCircle, size: 19)))),
                      Tooltip(tooltip: (_) => Text(_showDebug ? 'Hide playback diagnostics' : 'Playback diagnostics'),
                        child: ControlButton(filled: true, label: _showDebug ? 'Hide playback diagnostics' : 'Playback diagnostics', onTap: _toggleDebug,
                          icon: Icon(LucideIcons.info, size: 19,
                            color: _showDebug ? const Color(0xFFFF80AC) : Colors.white))),
                    ]),
                  ],
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PositionDisplay(player: player, visible: _showControls),
                    const SizedBox(height: 4),
                    RepaintBoundary(child: SeekSlider(player: player,
                      visible: _showControls, commentMarkers: _commentMarkers)),
                    const SizedBox(height: 8),
                    LayoutBuilder(builder: (context, constraints) {
                      final controls = [
                        if (!Api.isMobile()) VolumeButton(player: player),
                        if (_isShow && !_offline && !widget.partyActive) ...[
                          EpisodeDrawer(showData: _showData, tmdbId: mediaId),
                          ControlButton(label: 'Next episode', onTap: _playNextEpisode,
                            icon: const Icon(LucideIcons.skipForward, size: 20)),
                        ],
                        SubtitleAudioMenuButton(
                          key: ValueKey((mediaId, _isShow ? episode.seasonNumber : null,
                            _isShow ? episode.episodeNumber : null)),
                          player: player, mediaId: mediaId,
                          onAudioSelected: widget.onAudioSelected,
                          onSubtitleSelected: widget.onSubtitleSelected,
                          season: _isShow ? episode.seasonNumber : null,
                          episode: _isShow ? episode.episodeNumber : null,
                          onChanged: () => setState(() {})),
                        PlayerSettingsMenuButton(player: player),
                        ControlButton(label: _isFullscreen() ? 'Exit full screen' : 'Enter full screen', onTap: _toggleFullscreen,
                          icon: Icon(_isFullscreen() ? RadixIcons.exitFullScreen : RadixIcons.enterFullScreen, size: 20)),
                      ];
                      return Align(alignment: Alignment.centerRight,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: _glassTransport(child: Row(mainAxisSize: MainAxisSize.min, children: controls)),
                        ));
                    }),
                  ],
                ),
              ],
            ),
        ),
      ],
    );
  }
}
