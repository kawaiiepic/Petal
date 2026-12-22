import 'dart:io' as qa;
import 'package:petal/pages/player/playback_error_guard.dart';
import 'package:petal/api/watch_party.dart';
import 'package:petal/widgets/watch_party_dialog.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/api/retained_player.dart';
import 'package:petal/pages/player/player_theme.dart';
import 'package:petal/api/playback_volume_store.dart';
import 'package:petal/api/playback_preferences.dart';
import 'package:petal/pages/player/overlay/playback_recovery_overlay.dart';
import 'package:petal/api/offline_progress_sync.dart';
import 'package:petal/api/playback_media_session.dart';
import 'package:petal/models/playback_item.dart';
import 'package:petal/pages/player/playback_scope.dart';

import 'dart:async';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:uuid/uuid.dart';

import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/discord_presence.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/api/external_player.dart';
import 'package:petal/api/playback_source.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/models/episode.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/stream_item.dart';
import 'package:petal/pages/player/overlay/player_controls.dart';
import 'package:petal/pages/player/player_orientation.dart';
import 'package:petal/utils/watch_progress.dart';
import 'package:petal/widgets/player_dismiss_gestures.dart';
import 'package:rxdart/rxdart.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class StreamPlayer extends StatefulWidget {
  final String? partyCode;
  final String? handoff;
  final int mediaId;
  final Episode? episode;
  final StreamItem? stream;
  final double? progress;
  final RetainedMedia? resumeMedia;
  const StreamPlayer({
    super.key,
    required this.mediaId,
    required this.episode,
    this.stream,
    this.progress,
    this.partyCode,
    this.handoff,
    this.resumeMedia,
  });

  @override
  State<StatefulWidget> createState() => StreamPlayerState();
}

class StreamPlayerState extends State<StreamPlayer> {
  late PlaybackItem _item;
  bool _switching = true;
  bool _manualAudio = false;
  (String, bool)? _manualSubtitlePreference;
  bool _syncSuspended = false;
  final _errorGuard = PlaybackErrorGuard();
  bool _warnedAudio = false;
  String? _failure;
  double _lastGoodProgress = 0;
  List<StreamItem>? _alternateSources;
  bool _loadingSources = false;
  MediaType mediaType = MediaType.movie;
  final _retained = RetainedPlayer.instance;
  late final int _lease;
  bool get _ownsPlayer => _retained.owns(_lease);
  Player get player => _retained.player;
  VideoController get controller => _retained.controller;
  final _videoKey = GlobalKey<VideoState>();
  PlaybackMediaSession get _mediaSession => _retained.mediaSession;
  Future<void>? _opening;
  bool _externalHandoff = false;
  StreamItem? selectedStream;
  bool get isOffline => _item.isOffline;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  String? _profileKey;
  bool _resumeApplied = false;
  double? _lastWrittenProgress;
  bool zoomVideo = false;
  bool _finishedThisSession = false;

  Timer? _saveProgress;
  Timer? _presenceTimer;
  late final WatchParty _party;
  bool _partyDialogOpen = false;

  Future<void> _openParty(BuildContext anchor) async {
    if (_partyDialogOpen) return;
    if (_party.code == null && !_party.ready()) {
      _partyMessage('Start playback before hosting a watch party.');
      return;
    }
    _partyDialogOpen = true;
    try {
      await showPartyControls(anchor, _party);
    } catch (_) {
      if (mounted) _partyMessage('Could not start a watch party. Check your connection.');
    } finally {
      _partyDialogOpen = false;
      if (mounted) setState(() {});
    }
  }

  void _partyMessage(String message) {
    if (!mounted) return;
    setState(() {});
    showToast(context: context, builder: (_, _) => Text(message));
  }

  String _playbackId = const Uuid().v4();
  String? _incoming;
  bool _transferred = false;
  final _presenceClient = BackendApi.presence;

  Future<int?> _pauseForTransfer(String playbackId) async {
    if (playbackId != _playbackId || !_ownsPlayer || _switching || _leaving ||
        _failure != null || _party.code != null || !identical(_item, _presenceItem) ||
        _profileKey != BackendApi.profileCacheKey) return null;
    _transferred = true;
    try {
      await player.pause();
      if (!_ownsPlayer || _switching || playbackId != _playbackId || player.state.playing) return null;
      return player.state.position.inMilliseconds;
    } finally {
      if (player.state.playing) _transferred = false;
    }
  }

  bool _presenceSent = false;
  PlaybackItem? _presenceItem;
  String? _presenceTitle, _presenceEpisodeTitle;

  void _stopPresence() {
    if (_presenceSent && _profileKey == BackendApi.profileCacheKey && _ownsPlayer) {
      BackendApi.presence?.sendStop();
    }
    _presenceSent = false;
  }

  void _publishPresence() {
    if (_transferred) return;
    if (!mounted || !_ownsPlayer || _profileKey == null ||
        _profileKey != BackendApi.profileCacheKey || _leaving || _switching ||
        _failure != null || isOffline || player.state.completed ||
        player.state.duration <= Duration.zero || _item.mediaId <= 0) {
      _stopPresence();
      return;
    }
    final ep = _item.episode;
    if (!identical(_presenceItem, _item) || _presenceTitle == null) return;
    BackendApi.presence?.sendHeartbeat(playbackId: _party.code == null ? _playbackId : null,
      device: defaultTargetPlatform.name, tmdbId: _item.mediaId,
      mediaType: ep == null ? 'movie' : 'show', season: ep?.seasonNumber,
      episode: ep?.episodeNumber, position: player.state.position.inSeconds,
      duration: player.state.duration.inSeconds, title: _presenceTitle,
      episodeTitle: _presenceEpisodeTitle, playing: player.state.playing);
    _presenceSent = true;
  }

  Future<void> _loadPresenceTitle() async {
    final item = _item;
    if (!identical(_presenceItem, item)) _playbackId = const Uuid().v4();
    _presenceItem = item;
    _presenceTitle = null;
    _presenceEpisodeTitle = null;
    try {
      final ep = item.episode;
      if (ep == null) {
        final movie = await TMDB.movie(item.mediaId);
        if (!mounted || !_ownsPlayer || !identical(item, _item)) return;
        _presenceTitle = movie.title;
      } else {
        final show = await TMDB.tvShow(item.mediaId);
        if (!mounted || !_ownsPlayer || !identical(item, _item)) return;
        _presenceTitle = show.name;
        try {
          final episode = await TMDB.tvEpisode(item.mediaId, ep.seasonNumber, ep.episodeNumber);
          if (!mounted || !_ownsPlayer || !identical(item, _item)) return;
          _presenceEpisodeTitle = episode.name;
        } catch (_) {}
      }
    } catch (_) {
      if (!mounted || !_ownsPlayer || !identical(item, _item)) return;
      _presenceTitle = 'Media ${item.mediaId}';
    }
    _publishPresence();
  }
  StreamSubscription<(bool, Duration)>? _discordSub;
  int _discordUpdate = 0;

  @override
  void initState() {
    super.initState();
    final candidate = widget.resumeMedia;
    final retained = candidate != null &&
        candidate.profileKey == BackendApi.profileCacheKey &&
        identical(_retained.loaded, candidate) ? candidate : null;
    _lease = _retained.acquire();
    _incoming = widget.handoff;
    _presenceClient?.pauseForTransfer = _pauseForTransfer;
    _item = retained?.item ?? PlaybackItem(
      mediaId: widget.mediaId,
      episode: widget.episode,
      stream: widget.stream,
      progress: widget.progress,
    );

    if (_item.episode != null) mediaType = MediaType.show;

    PlayerOrientation.lockLandscape();

    _profileKey = BackendApi.profileCacheKey;
    _party = WatchParty(player: player, media: _item.mediaId, episode: () => _item.episode,
      ready: () => mounted && _ownsPlayer && !_switching && !_leaving && _failure == null &&
          !isOffline && _profileKey == BackendApi.profileCacheKey && player.state.duration > Duration.zero,
      onEnded: _partyMessage);
    if (widget.partyCode case final code?) _party.join(code);

    if (isOffline) {
      OfflineProgressSync.instance.suspend();
      _syncSuspended = true;
    }
    PlaybackPreferences.instance.load();
    PlaybackPreferences.instance.addListener(_preferencesChanged);
    saveProgressTask();


    _subscriptions.add(
      player.stream.error.listen((event) {
        qa.stderr.writeln('QA media error: $event');
        if (!mounted || !_ownsPlayer || _switching || _leaving || _failure != null) return;
        if (PlaybackErrorGuard.isAudioOutputWarning(event)) {
          if (!_warnedAudio) setState(() => _warnedAudio = true);
          return;
        }
        final item = _item;
        _errorGuard.check(
          position: () => player.state.position,
          completed: () => !mounted || !_ownsPlayer || _switching || _leaving ||
              !identical(item, _item) || player.state.completed,
          onStalled: _handleFailure,
        );
      }),
    );

    _watchPlayback();
    _presenceTimer = Timer.periodic(const Duration(seconds: 10), (_) => _publishPresence());
    _subscriptions.add(player.stream.playing.listen((playing) {
      if (playing) _transferred = false;
      _publishPresence();
      if (_party.hosting) unawaited(_party.sync());
    }));
    _subscriptions.add(player.stream.buffering.listen((_) {
      if (_party.hosting) unawaited(_party.sync());
    }));
    _opening = _retained.serialize(() async {
      if (!mounted || !_ownsPlayer) return;
      if (retained != null && _retained.loaded == retained) {
        selectedStream = retained.source;
        _resumeApplied = true;
        _lastGoodProgress = _ratio();
        _finishedThisSession = retained.finished;
        _lastWrittenProgress = retained.lastWritten;
        setState(() => _switching = false);
        await player.play();
        if (mounted && _ownsPlayer && !isOffline) { _setupDiscord(); unawaited(_loadPresenceTitle()); }
      } else {
        await player.stop();
        if (mounted && _ownsPlayer) await _startStream();
      }
    });
    unawaited(_opening!.catchError((Object _) {
      if (mounted && _ownsPlayer) _handleFailure();
    }));
  }

  bool _leaving = false;

  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    _stopPresence();
    try {
      if (_ownsPlayer) await player.pause();
      await _saveCurrentProgress();
      await PlayerOrientation.restorePortrait();
      if (mounted &&
          ModalRoute.of(context)?.isCurrent == true &&
          Navigator.of(context).canPop()) {
        context.pop();
      }
    } finally {
      _leaving = false;
    }
  }

  void _setupDiscord() {
    if (isOffline) return;
    _discordSub?.cancel();
    _discordUpdate++;
    final item = _item;

    final stream$ = Rx.combineLatest2<bool, Duration, (bool, Duration)>(
      player.stream.playing.startWith(player.state.playing),
      player.stream.duration.startWith(player.state.duration),
      (playing, duration) => (playing, duration),
    ).where((data) => data.$2 > Duration.zero).distinct();

    _discordSub = stream$.listen((data) async {
      final update = ++_discordUpdate;
      bool isCurrent() =>
          mounted &&
          _ownsPlayer &&
          !_leaving &&
          !_switching &&
          _failure == null &&
          identical(item, _item) &&
          update == _discordUpdate;

      if (!isCurrent()) return;
      try {
        final episode = item.episode;
        if (episode != null) {
          final show = await TMDB.tvShow(item.mediaId);
          if (!isCurrent()) return;
          final ep = await TMDB.tvEpisode(
            item.mediaId,
            episode.seasonNumber,
            episode.episodeNumber,
          );
          if (!isCurrent()) return;
          await Discord.updateStatus(
            show.name,
            '${ep.seasonNumber}x${ep.episodeNumber} ${ep.name}',
            player.state.position,
            data.$2,
            ep.stillUrl ?? '',
            data.$1,
            isCurrent: isCurrent,
          );
        } else {
          final movie = await TMDB.movie(item.mediaId);
          if (!isCurrent()) return;
          await Discord.updateStatus(
            movie.releaseDate == null ? movie.title : '${movie.title} (${movie.releaseDate!.year})',
            movie.genres.map((genre) => genre.name).join(', '),
            player.state.position,
            data.$2,
            movie.images?.posters.firstOrNull?.url ?? '',
            data.$1,
            isCurrent: isCurrent,
          );
        }
      } catch (_) {
        // Missing metadata and Discord outages must not interrupt playback.
      }
    });
  }

  double _ratio() {
    final duration = player.state.duration.inMilliseconds;
    if (duration <= 0) return 0;
    return (player.state.position.inMilliseconds / duration).clamp(0.0, 1.0);
  }

  Future<void> _writeProgress(double value) async {
    if (_transferred) return;
    final completion = WatchProgress.storedCompletion(value);
    if (_lastWrittenProgress == completion) return;
    _lastWrittenProgress = completion;
    try {
      if (isOffline) {
        final download = _item.stream?.download;
        if (download != null)
          await DownloadManager.setPlaybackProgress(
            download.id,
            completion,
            profileKey: _profileKey,
          );
        return;
      }
      if (_profileKey == null || _profileKey != BackendApi.profileCacheKey)
        return;
      await BackendApi.setProgress(
        _item.mediaId,
        mediaType,
        completion,
        season: _item.episode?.seasonNumber,
        episode: _item.episode?.episodeNumber,
      );
    } catch (_) {
      if (_lastWrittenProgress == completion) _lastWrittenProgress = null;
      // A failed save must not interrupt playback or trigger online fallback.
    }
  }

  Future<void> _saveCurrentProgress({bool duringSwitch = false}) async {
    if (!_ownsPlayer || (_switching && !duringSwitch)) return;
    if (player.state.duration <= Duration.zero && _failure == null) return;
    final ratio = _failure == null ? _ratio() : _lastGoodProgress;
    if (ratio <= 0 && !_finishedThisSession) return;
    await _writeProgress(_finishedThisSession ? 1 : ratio);
  }

  void saveProgressTask() {
    _saveProgress = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _saveCurrentProgress(),
    );
  }

  void _applyResume() {
    final progress = _item.progress ?? 0;
    if (!_ownsPlayer || _switching ||
        _resumeApplied ||
        progress <= 0 ||
        player.state.duration <= Duration.zero)
      return;
    _resumeApplied = true;
    player.seek(player.state.duration * progress.clamp(0, 1));
  }

  void _watchPlayback() {
    _subscriptions.add(
      player.stream.position.listen((position) {
        if (position.inSeconds < 10) qa.stderr.writeln('QA video $_lease position $position');
        if (!_ownsPlayer || _switching || _failure != null) return;
        if (_ratio() > 0) _lastGoodProgress = _ratio();
        if (_finishedThisSession &&
            position.inSeconds <= 5 &&
            player.state.playing &&
            !player.state.completed) {
          _finishedThisSession = false;
          _writeProgress(0.01);
        }
        if (!_finishedThisSession && WatchProgress.isWatched(_ratio())) {
          _finishedThisSession = true;
          _writeProgress(1);
        }
      }),
    );
    _subscriptions.add(
      player.stream.completed.listen((done) {
        if (!_ownsPlayer || _switching || _failure != null) return;
        // End-of-file alone is not evidence of 90% progress.
        if (done) _stopPresence();
        if (done &&
            !_finishedThisSession &&
            WatchProgress.isWatched(_ratio())) {
          _finishedThisSession = true;
          _writeProgress(1);
        }
      }),
    );
    _subscriptions.add(player.stream.duration.listen((_) => _applyResume()));
    _subscriptions.add(
      player.stream.tracks.listen((tracks) {
        if (!_ownsPlayer || _switching || _failure != null) return;
        applyPreferredTracks(
          audios: tracks.audio,
          subtitles: tracks.subtitle,
          audioLang: PlaybackPreferences.instance.audioLanguage,
          subtitleLang: PlaybackPreferences.instance.subtitleLanguage,
        );
        _applyResume();
      }),
    );
  }

  Widget buildToast(BuildContext context, ToastOverlay overlay) {
    return PetalCard(
      child: Basic(
        title: const Text('Stream failed to load'),
        subtitle: Text(selectedStream?.title ?? _item.stream?.title ?? 'Video'),
        trailing: PetalButton.primary(
          onPressed: () {
            overlay.close();
          },
          child: const Text('Retry'),
        ),
        trailingAlignment: Alignment.center,
      ),
    );
  }

  void _handleFailure() {
    qa.stderr.writeln('QA failure $_lease ${StackTrace.current}');
    _errorGuard.cancel();
    if (!mounted || !_ownsPlayer || _failure != null) return;
    if (!_switching && _ratio() > 0) _lastGoodProgress = _ratio();
    _discordSub?.cancel();
    () async {
      try {
        final video = _videoKey.currentState;
        if (video != null && video.isFullscreen()) await video.exitFullscreen();
      } catch (_) {}
    }();
    player.pause().catchError((Object _) {});
    setState(() {
      _failure = 'Playback interrupted';
      _switching = false;
    });
  }

  void _onSubtitleSelected(SubtitleTrack track) {
    final language = track.language?.trim().toLowerCase();
    _manualSubtitlePreference = (
      language == null || language.isEmpty
          ? PlaybackPreferences.instance.subtitleLanguage
          : language,
      track.id != 'no',
    );
  }

  void _preferencesChanged() {
    final prefs = PlaybackPreferences.instance;
    if (_manualSubtitlePreference != (prefs.subtitleLanguage, prefs.subtitles)) {
      _manualSubtitlePreference = null;
    }
    if (mounted) {
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted)
          _videoKey.currentState?.setSubtitleViewPadding(
            EdgeInsets.fromLTRB(
              16,
              0,
              16,
              PlaybackPreferences.instance.subtitleBottom,
            ),
          );
      });
    }
    if (!mounted || !_ownsPlayer || _switching || _failure != null) return;
    PlaybackPreferences.instance.apply(player).catchError((Object _) {});
    final tracks = player.state.tracks;
    applyPreferredTracks(
      audios: tracks.audio,
      subtitles: tracks.subtitle,
      audioLang: PlaybackPreferences.instance.audioLanguage,
      subtitleLang: PlaybackPreferences.instance.subtitleLanguage,
    );
  }

  Future<void> _recover({StreamItem? source}) async {
    if (_switching || !mounted) return;
    final previous = _item;
    final selected = source ?? selectedStream ?? previous.stream;
    setState(() {
      _failure = null;
      _switching = true;
      _alternateSources = null;
    });
    _item = PlaybackItem(
      mediaId: previous.mediaId,
      episode: previous.episode,
      stream: selected,
      progress: _lastGoodProgress,
    );
    if (isOffline && !_syncSuspended) {
      OfflineProgressSync.instance.suspend();
      _syncSuspended = true;
    }
    _resumeApplied = false;
    try {
      await player.setVolume(
        PlaybackVolumeStore.instance.value ?? player.state.volume,
      );
    } catch (_) {}
    await _runOpening();
  }

  Future<void> _findRecoverySources() async {
    if (isOffline || _loadingSources) return;
    setState(() => _loadingSources = true);
    try {
      final sources = await PlaybackSource.options(
        mediaId: _item.mediaId,
        episode: _item.episode,
      );
      if (mounted)
        setState(
          () => _alternateSources = sources
              .where((source) => source.url != selectedStream?.url)
              .toList(),
        );
    } catch (_) {
      if (mounted) setState(() => _alternateSources = []);
    }
    if (mounted) setState(() => _loadingSources = false);
  }

  Future<void> _playEpisode(Episode next) async {
    if (_switching || isOffline || !mounted || _party.code != null) return;
    _party.leave();
    _errorGuard.cancel();
    setState(() => _switching = true);
    try {
      await player.pause();
      await _saveCurrentProgress(duringSwitch: true);
      if (!mounted) return;
      await _discordSub?.cancel();
      _item = PlaybackItem(mediaId: _item.mediaId, episode: next, progress: 0);
      mediaType = MediaType.show;
      _resumeApplied = false;
      _finishedThisSession = false;
      _lastWrittenProgress = null;
      selectedStream = null;
      _lastGoodProgress = 0;
      _failure = null;
      await _runOpening();
    } catch (_) {
      if (!mounted) return;
      setState(() => _switching = false);
      showToast(
        context: context,
        builder: buildToast,
        location: ToastLocation.bottomLeft,
      );
    }
  }

  Future<void> _runOpening() {
    final task = _retained.serialize(() async {
      if (mounted && _ownsPlayer) await _startStream();
    });
    _opening = task;
    return task;
  }

  Future<void> _startStream() async {
    _warnedAudio = false;
    try {
      final stream = await PlaybackSource.resolve(
        mediaId: _item.mediaId,
        episode: _item.episode,
        selected: _item.stream,
      );
      if (!mounted || !_ownsPlayer) return;
      if (stream == null) {
        _handleFailure();
        return;
      }
      selectedStream = stream;
      if (!isOffline && _incoming == null && _party.code == null &&
          _item.stream == null &&
          await ExternalPlayer.openTracked(
            stream: stream,
            mediaId: _item.mediaId,
            episode: _item.episode,
            label: stream.title,
          )) {
        _externalHandoff = true;
        if (mounted && _ownsPlayer) await _leave();
        return;
      }
      await _mediaSession.open(
        Media(
          stream.url,
          extras: {
            'mediaId': _item.mediaId,
            'episode': _item.episode,
            'offline': isOffline,
            'title': stream.download?.displayTitle ?? stream.title,
            'subtitle': stream.download?.episodeLabel,
          },
        ),
        beforePlay: () async {
          if (!mounted || !_ownsPlayer || _failure != null)
            throw StateError('Playback opening cancelled');
          await PlaybackPreferences.instance.apply(player);
          if (!mounted || !_ownsPlayer) throw StateError('Playback opening cancelled');
          if (_incoming case final playbackId?) {
            final client = _presenceClient;
            if (client == null || !identical(client, BackendApi.presence)) throw StateError('Profile changed');
            if (player.state.duration <= Duration.zero) {
              await player.stream.duration.firstWhere((d) => d > Duration.zero)
                  .timeout(const Duration(seconds: 15));
            }
            if (!mounted || !_ownsPlayer || _leaving || !identical(client, BackendApi.presence)) {
              throw StateError('Transfer cancelled');
            }
            final position = await client.takeOver(playbackId);
            if (!mounted || !_ownsPlayer || _leaving || !identical(client, BackendApi.presence)) {
              throw StateError('Transfer cancelled');
            }
            await player.seek(Duration(milliseconds: position.clamp(0, player.state.duration.inMilliseconds)));
            if (!mounted || !_ownsPlayer || _leaving || !identical(client, BackendApi.presence)) {
              throw StateError('Transfer cancelled');
            }
            _resumeApplied = true;
            _incoming = null;
          }
          _manualAudio = false;
          _manualSubtitlePreference = null;
          _switching = false;
          final tracks = player.state.tracks;
          applyPreferredTracks(
            audios: tracks.audio,
            subtitles: tracks.subtitle,
            audioLang: PlaybackPreferences.instance.audioLanguage,
            subtitleLang: PlaybackPreferences.instance.subtitleLanguage,
          );
          _applyResume();
        },
      );
      if (!mounted || !_ownsPlayer) return;
      _retained.loaded = RetainedMedia(item: _item, source: stream, profileKey: _profileKey);
      if (_party.code != null) unawaited(_party.sync());
      setState(() => _switching = false);
      if (!isOffline) { _setupDiscord(); unawaited(_loadPresenceTitle()); }
    } catch (error, trace) {
      qa.stderr.writeln('QA startup: $error $trace');
      if (mounted) _handleFailure();
    }
  }

  bool _matchesLanguage(String? language, String? title, String preferred) {
    String baseLanguage(String tag) =>
        tag.toLowerCase().trim().split(RegExp('[-_]')).first;
    final want = baseLanguage(preferred);
    final lang = baseLanguage(language ?? '');
    final name = (title ?? '').toLowerCase();

    if (want.isEmpty) return false;

    const aliases = <String, Set<String>>{
      'en': {'en', 'eng', 'en-us', 'en-gb', 'english'},
      'eng': {'en', 'eng', 'en-us', 'en-gb', 'english'},
      'ja': {'ja', 'jpn', 'jp', 'japanese'},
      'jpn': {'ja', 'jpn', 'jp', 'japanese'},
      'ko': {'ko', 'kor', 'korean'},
      'zh': {'zh', 'chi', 'zho', 'chinese', 'cmn'},
      'es': {'es', 'spa', 'spanish'},
      'fr': {'fr', 'fra', 'fre', 'french'},
      'de': {'de', 'deu', 'ger', 'german'},
      'pt': {'pt', 'por', 'portuguese'},
      'ru': {'ru', 'rus', 'russian'},
      'it': {'it', 'ita', 'italian'},
      'vi': {'vi', 'vie', 'vietnamese'},
    };

    final names = aliases.values.firstWhere(
      (names) => names.contains(want),
      orElse: () => {want},
    );
    if (names.contains(lang)) return true;
    return names.any(
      (n) => n.length > 2 && RegExp('\\b${RegExp.escape(n)}\\b').hasMatch(name),
    );
  }

  bool _isCommentary(String? title) {
    final name = (title ?? '').toLowerCase();
    return name.contains('commentary') ||
        RegExp(r'\bcomment(ary)?\b').hasMatch(name);
  }

  bool _isAudioDescription(String? title) {
    final name = (title ?? '').toLowerCase();
    return name.contains('audio description') ||
        name.contains('audio-description') ||
        name.contains('described') ||
        name.contains('visually impaired') ||
        RegExp(r'\b(ad|dvb-ad|sadh)\b').hasMatch(name) ||
        name.contains('descriptive');
  }

  T? pickTrack<T>({
    required List<T> tracks,
    required String preferred,
    required String? Function(T t) language,
    required String? Function(T t) title,
    bool preferCommentary = false,
    bool allowCommentary = true,
    bool preferAd = false,
    bool allowAd = true,
  }) {
    bool ok(T t) {
      final commentary = _isCommentary(title(t));
      final ad = _isAudioDescription(title(t));

      if (preferAd && !ad) return false;
      if (!allowAd && ad) return false;
      if (preferCommentary && !commentary) return false;
      if (!allowCommentary && commentary) return false;

      return _matchesLanguage(language(t), title(t), preferred);
    }

    final matches = tracks.where(ok).toList();
    if (matches.isEmpty && preferAd) {
      return pickTrack(
        tracks: tracks,
        preferred: preferred,
        language: language,
        title: title,
        preferCommentary: preferCommentary,
        allowCommentary: allowCommentary,
        preferAd: false,
        allowAd: allowAd,
      );
    }
    return matches.firstOrNull;
  }

  AudioTrack? preferredAudioTrack(List<AudioTrack> audios, String language) {
    final tracks = audios.where((t) => t.id != 'auto' && t.id != 'no');
    final ordinary = tracks.where(
      (t) => !_isAudioDescription(t.title) && !_isCommentary(t.title),
    );
    return pickTrack<AudioTrack>(
          tracks: ordinary.toList(),
          preferred: language,
          language: (t) => t.language,
          title: (t) => t.title,
        ) ??
        ordinary.firstOrNull ??
        tracks.firstOrNull;
  }

  void applyPreferredTracks({
    required List<AudioTrack> audios,
    required List<SubtitleTrack> subtitles,
    required String audioLang,
    required String subtitleLang,
  }) {
    if (!_manualAudio) {
      final audio = preferredAudioTrack(audios, audioLang);
      if (audio != null && player.state.track.audio.id != audio.id) {
        player.setAudioTrack(audio);
      }
    }

    if (_manualSubtitlePreference != null) return;
    if (!PlaybackPreferences.instance.subtitles) {
      player.setSubtitleTrack(SubtitleTrack.no());
      return;
    }
    final sub = pickTrack<SubtitleTrack>(
      tracks: subtitles,
      preferred: subtitleLang,
      language: (t) => t.language,
      title: (t) => t.title,
      preferCommentary: false,
      allowCommentary: true,
      preferAd: false,
      allowAd: true,
    );
    if (sub != null) {
      player.setSubtitleTrack(sub);
    }
  }

  Future<void> closeStream() async {
    print("Progress is: ${_ratio()}");
  }

  @override
  void dispose() {
    _errorGuard.cancel();
    if (_presenceClient?.pauseForTransfer == _pauseForTransfer) _presenceClient?.pauseForTransfer = null;
    _party.dispose();
    _presenceTimer?.cancel();
    _stopPresence();
    final owns = _ownsPlayer;
    if (owns) {
      unawaited(_saveCurrentProgress());
      final loaded = _retained.loaded;
      final keep = !_externalHandoff && _failure == null && !_switching &&
          loaded != null && identical(loaded.item, _item);
      _retained.release(_lease, keep ? RetainedMedia(item: _item,
        source: loaded.source, finished: _finishedThisSession,
        lastWritten: _lastWrittenProgress, profileKey: _profileKey,
        position: player.state.position, duration: player.state.duration) : null);
    }
    PlaybackPreferences.instance.removeListener(_preferencesChanged);
    if (_syncSuspended) OfflineProgressSync.instance.resume();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _saveProgress?.cancel();
    _discordSub?.cancel();
    if (owns && !isOffline) unawaited(Discord.resetStatus());
    if (owns) PlayerOrientation.restorePortrait();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PlayerTheme(
      child: PlayerDismissGestures(
        onDismiss: () => unawaited(_leave()),
        child: PopScope(
          onPopInvokedWithResult: (didPop, result) {
            PlayerOrientation.restorePortrait();
          },
          child: PlaybackScope(
            playEpisode: _playEpisode,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Colors.black),
                Video(
                  key: _videoKey,
                  controller: controller,
                  subtitleViewConfiguration: SubtitleViewConfiguration(
                    style: TextStyle(
                      fontSize: PlaybackPreferences.instance.subtitleSize,
                      color: Colors.white,
                      backgroundColor:
                          PlaybackPreferences.instance.subtitleBackground
                          ? const Color(0xAA000000)
                          : const Color(0x00000000),
                      shadows: [
                        for (final offset in [
                          const Offset(-1, -1),
                          const Offset(-1, 1),
                          const Offset(1, -1),
                          const Offset(1, 1),
                        ])
                          Shadow(
                            color: const Color(0xFF000000),
                            offset:
                                offset *
                                PlaybackPreferences.instance.subtitleOutline,
                            blurRadius:
                                PlaybackPreferences.instance.subtitleOutline,
                          ),
                      ],
                    ),
                    padding: EdgeInsets.fromLTRB(
                      16,
                      0,
                      16,
                      PlaybackPreferences.instance.subtitleBottom,
                    ),
                  ),
                  controls: (state) => PlaybackScope(
                    playEpisode: _playEpisode,
                    child: PlayerTheme(
                      child: PlayerControls(
                        state: state,
                        audioUnavailable: _warnedAudio,
                        partyActive: _party.code != null,
                        onParty: isOffline || _profileKey == null ? null : _openParty,
                        onAudioSelected: () => _manualAudio = true,
                        onSubtitleSelected: _onSubtitleSelected,
                      ),
                    ),
                  ),
                  fit: BoxFit.contain,
                  pip: const PipConfig(
                    autoEnter: true,
                    preferredSize: Size(1920 / 5, 1080 / 5),
                  ),
                ),
                if (_failure != null)
                  Positioned.fill(
                    child: PlaybackRecoveryOverlay(
                      transferring: _incoming != null,
                      offline: isOffline,
                      loading: _loadingSources,
                      sources: _alternateSources,
                      retry: () => _recover(),
                      findSources: _findRecoverySources,
                      choose: (source) => _recover(source: source),
                      close: _leave,
                    ),
                  ),
                if (_switching)
                  const Positioned.fill(
                    child: AbsorbPointer(
                      child: ColoredBox(
                        color: Color(0x80101018),
                        child: Center(child: PetalActivityIndicator()),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
