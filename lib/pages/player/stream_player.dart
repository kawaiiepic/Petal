import 'package:petal/pages/player/playback_error_guard.dart';
import 'package:petal/api/watch_party.dart';
import 'package:petal/widgets/watch_party_dialog.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/api/decoder_recovery.dart';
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
import 'package:petal/api/episode_sources.dart';
import 'package:petal/api/show_tracks.dart';
import 'package:petal/api/system_media.dart';
import 'package:petal/utils/track_language.dart';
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
  ShowTracks? _showTracks;
  bool _remembered = false;
  (String, bool)? _manualSubtitlePreference;
  bool _syncSuspended = false;
  final _errorGuard = PlaybackErrorGuard();
  DecoderRecovery? _decoderRecovery;
  bool _warnedAudio = false;
  String? _failure;
  double _lastGoodProgress = 0;
  List<StreamItem>? _alternateSources;
  bool _loadingSources = false;
  int _attempt = 0;
  final _failedUrls = <String>{};
  late bool _explicit;
  Timer? _retryTimer;
  // Consecutive autoplayed episodes without input; shared with fullscreen.
  final _autoplays = ValueNotifier<int>(0);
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
    final generation = ++_discordUpdate;
    _discordSub?.cancel();
    bool current() => mounted && _ownsPlayer && identical(item, _item) &&
        generation == _discordUpdate && !_switching && _failure == null && !_leaving;
    _presenceItem = item;
    _presenceTitle = null;
    _presenceEpisodeTitle = null;
    try {
      final ep = item.episode;
      if (ep == null) {
        final movie = await TMDB.movie(item.mediaId);
        if (!current()) return;
        _presenceTitle = movie.title;
        _setupDiscord(
          movie.releaseDate == null ? movie.title : '${movie.title} (${movie.releaseDate!.year})',
          movie.genres.map((genre) => genre.name).join(', '),
          movie.images?.posters.firstOrNull?.url ?? '',
        );
      } else {
        final show = await TMDB.tvShow(item.mediaId);
        if (!current()) return;
        _presenceTitle = show.name;
        try {
          final episode = await TMDB.tvEpisode(item.mediaId, ep.seasonNumber, ep.episodeNumber);
          if (!current()) return;
          _presenceEpisodeTitle = episode.name;
          _setupDiscord(show.name,
            '${episode.seasonNumber}x${episode.episodeNumber} ${episode.name}',
            episode.stillUrl ?? '');
        } catch (_) {
          if (!current()) return;
        }
      }
    } catch (_) {
      if (!current()) return;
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

    _explicit = _item.stream != null;
    _lastGoodProgress = _item.progress ?? 0;
    if (_item.episode != null) mediaType = MediaType.show;

    PlayerOrientation.lockLandscape();
    unawaited(SystemMedia.instance.attach(this, player));

    _profileKey = BackendApi.profileCacheKey;
    if (_profileKey != null && _item.episode != null) _showTracks = ShowTracks(_profileKey!, _item.mediaId);
    final tracksReady = _showTracks?.load();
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
        if (!mounted || !_ownsPlayer || _switching || _leaving || _failure != null) return;
        if (PlaybackErrorGuard.isAudioOutputWarning(event)) {
          if (!_warnedAudio) setState(() => _warnedAudio = true);
          return;
        }
        // A stationary clock is expected while the user has paused a loaded item.
        if (!player.state.playing && player.state.duration > Duration.zero) return;
        final item = _item;
        _errorGuard.check(
          position: () => player.state.position,
          completed: () => !mounted || !_ownsPlayer || _switching || _leaving ||
              !identical(item, _item) || player.state.completed,
          onStalled: _handleFailure,
        );
      }),
    );

    _decoderRecovery = DecoderRecovery.forPlayer(player)?..start();
    _watchPlayback();
    _presenceTimer = Timer.periodic(const Duration(seconds: 10), (_) => _publishPresence());
    _subscriptions.add(player.stream.playing.listen((playing) {
      if (playing) {
        _transferred = false;
        _decoderRecovery?.onPlaying();
      } else if (player.state.duration > Duration.zero) {
        _errorGuard.cancel();
      }
      _watchBuffer();
      _publishPresence();
      if (_party.hosting) unawaited(_party.sync());
    }));
    _subscriptions.add(player.stream.buffering.listen((_) {
      _watchBuffer();
      if (_party.hosting) unawaited(_party.sync());
    }));
    _opening = _retained.serialize(() async {
      await tracksReady;
      if (!mounted || !_ownsPlayer) return;
      if (retained != null && _retained.loaded == retained) {
        selectedStream = retained.source;
        _resumeApplied = true;
        _lastGoodProgress = _ratio();
        _finishedThisSession = retained.finished;
        _lastWrittenProgress = retained.lastWritten;
        setState(() => _switching = false);
        await player.play();
        if (mounted && _ownsPlayer && !isOffline) unawaited(_loadPresenceTitle());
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

  // Reuse the title lookup for the whole item, not one TMDB request per toggle.
  void _setupDiscord(String title, String subtitle, String artwork) {
    SystemMedia.instance.describe(this, title: title,
      subtitle: _item.episode == null ? null : subtitle, artwork: artwork);
    final item = _item;

    final stream$ = Rx.combineLatest2<bool, Duration, (bool, Duration)>(
      player.stream.playing.startWith(player.state.playing),
      player.stream.duration.startWith(player.state.duration),
      (playing, duration) => (playing, duration),
    ).where((data) => data.$2 > Duration.zero).distinct()
        .debounceTime(const Duration(milliseconds: 250));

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
      await Discord.updateStatus(
        title, subtitle, player.state.position, data.$2, artwork, data.$1,
        isCurrent: isCurrent,
      );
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
      final current = _item;
      await BackendApi.setProgress(
        _item.mediaId,
        mediaType,
        completion,
        season: _item.episode?.seasonNumber,
        episode: _item.episode?.episodeNumber,
      );
      if (completion == 1 && current.episode != null && _party.code == null && mounted && _ownsPlayer && !isOffline) {
        unawaited(DownloadManager.downloadNext(_profileKey!, current.mediaId, current.episode!).catchError((Object _) {}));
      }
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
        if (!_ownsPlayer || _switching || _failure != null) return;
        if (_ratio() > 0) _lastGoodProgress = _ratio();
        if (!_remembered && position.inSeconds >= 5 && player.state.playing && !isOffline && _showTracks != null &&
            _party.code == null && selectedStream != null && _profileKey == BackendApi.profileCacheKey) {
          _remembered = true;
          EpisodeSources.remember(_profileKey!, _item.mediaId, selectedStream!).ignore();
        }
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

  void _watchBuffer() {
    _errorGuard.watchBuffer(
      waiting: () => mounted && _ownsPlayer && !_switching && !_leaving &&
          !isOffline && _failure == null && _party.code == null && !player.state.completed &&
          player.state.playing && player.state.buffering,
      position: () => player.state.position,
      onStalled: _handleFailure,
    );
  }

  void _handleFailure() {
    _errorGuard.cancel();
    if (!mounted || _leaving || !_ownsPlayer || _failure != null) return;
    if (!_switching && _ratio() > 0) _lastGoodProgress = _ratio();
    _discordSub?.cancel();
    if (!isOffline && !_transferred && _incoming == null &&
        _party.code == null && widget.partyCode == null && _profileKey == BackendApi.profileCacheKey &&
        PlaybackPreferences.instance.autoRecover && _attempt < (_explicit ? 1 : 2)) {
      _attempt++;
      if (selectedStream case final source?) _failedUrls.add(source.url);
      setState(() => _switching = true);
      player.pause().catchError((Object _) {});
      _retryTimer?.cancel();
      _retryTimer = Timer(Duration(seconds: _attempt), () {
        if (!mounted || !_ownsPlayer || _leaving) return;
        if (_party.code != null || _profileKey != BackendApi.profileCacheKey) {
          _attempt = 2;
          _handleFailure();
          return;
        }
        _item = PlaybackItem(mediaId: _item.mediaId, episode: _item.episode,
          stream: _attempt == 1 ? selectedStream ?? _item.stream : null, progress: _lastGoodProgress);
        _resumeApplied = false;
        unawaited(_runOpening());
      });
      return;
    }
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

  void _onAudioSelected(AudioTrack track) {
    _manualAudio = true;
    final show = _showTracks;
    if (show == null || show.profile != BackendApi.profileCacheKey) return;
    final language = TrackLanguage.normalize(track.language);
    if (language == null && track.id != 'auto') return;
    show.audio = language;
    show.save().ignore();
  }

  void _onSubtitleSelected(SubtitleTrack track) {
    final show = _showTracks;
    if (show != null && show.profile == BackendApi.profileCacheKey) {
      show.enabled = track.id != 'no';
      show.subtitle = TrackLanguage.normalize(track.language) ?? show.subtitle;
      show.save().ignore();
    }
    _manualSubtitlePreference = (
      TrackLanguage.normalize(track.language) ?? PlaybackPreferences.instance.subtitleLanguage,
      track.id != 'no',
    );
  }

  void _preferencesChanged() {
    final prefs = PlaybackPreferences.instance;
    if (_showTracks == null && _manualSubtitlePreference != (prefs.subtitleLanguage, prefs.subtitles)) {
      _manualSubtitlePreference = null;
    }
    if (mounted) {
      setState(() {});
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
    _explicit = true;
    _attempt = 2;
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
    if (_switching || !mounted || !_ownsPlayer || _party.code != null) return;
    final previous = _item;
    final local = isOffline ? await EpisodeSources.local(_item.mediaId, next) : null;
    if (!mounted || !_ownsPlayer || _switching || _leaving || !identical(previous, _item) || _party.code != null) return;
    if (isOffline && local == null) {
      showToast(context: context, builder: (_, _) => const Text('This download is missing or incomplete.'));
      return;
    }
    _party.leave();
    _errorGuard.cancel();
    setState(() => _switching = true);
    try {
      await player.pause();
      await _saveCurrentProgress(duringSwitch: true);
      if (!mounted) return;
      await _discordSub?.cancel();
      if (!mounted || !_ownsPlayer || _leaving) return;
      _attempt = 0;
      _failedUrls.clear();
      _explicit = false;
      final saved = local?.download?.playbackProgress ?? 0;
      _item = PlaybackItem(mediaId: _item.mediaId, episode: next, stream: local,
        progress: WatchProgress.isPartial(saved) ? saved : null);
      mediaType = MediaType.show;
      _resumeApplied = false;
      _finishedThisSession = false;
      _lastWrittenProgress = null;
      selectedStream = null;
      _lastGoodProgress = _item.progress ?? 0;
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
        profile: _profileKey,
        allowLocal: _incoming == null && widget.partyCode == null && _party.code == null && _attempt == 0,
        exclude: _attempt == 2 ? _failedUrls : const {},
      );
      if (!mounted || !_ownsPlayer) return;
      if (stream == null) {
        // An empty provider response is not a transient decoder failure.
        _attempt = 2;
        _handleFailure();
        return;
      }
      if (_leaving) return;
      selectedStream = stream;
      _remembered = false;
      if (stream.isLocal && !isOffline) {
        final saved = stream.download?.playbackProgress ?? 0;
        _item = PlaybackItem(mediaId: _item.mediaId, episode: _item.episode, stream: stream,
          progress: _item.progress ?? (WatchProgress.isPartial(saved) ? saved : 0));
        _lastGoodProgress = _item.progress ?? 0;
        if (!_syncSuspended) OfflineProgressSync.instance.suspend();
        _syncSuspended = true;
        _stopPresence();
        if (_presenceTitle != null) unawaited(Discord.resetStatus());
      }
      if (!isOffline && _attempt == 0 && _incoming == null && _party.code == null &&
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
      SystemMedia.instance.describe(this,
        title: stream.download?.displayTitle ?? 'Petal',
        subtitle: stream.download?.episodeLabel);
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
        shouldPlay: () => mounted && _ownsPlayer && !_leaving && _failure == null,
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
      if (_leaving || _failure != null || _switching) return;
      _retained.loaded = RetainedMedia(item: _item, source: stream, profileKey: _profileKey);
      if (_party.code != null) unawaited(_party.sync());
      setState(() => _switching = false);
      _watchBuffer();
      if (!isOffline) unawaited(_loadPresenceTitle());
    } catch (_) {
      if (mounted) _handleFailure();
    }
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

      return TrackLanguage.matches(language(t), title(t), preferred);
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
      final audio = preferredAudioTrack(audios, _showTracks?.audio ?? audioLang);
      if (audio != null && player.state.track.audio.id != audio.id) {
        player.setAudioTrack(audio);
      }
    }

    if (_manualSubtitlePreference != null) return;
    if (!(_showTracks?.enabled ?? PlaybackPreferences.instance.subtitles)) {
      player.setSubtitleTrack(SubtitleTrack.no());
      return;
    }
    final sub = pickTrack<SubtitleTrack>(
      tracks: subtitles,
      preferred: _showTracks?.subtitle ?? subtitleLang,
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

  @override
  void dispose() {
    _errorGuard.cancel();
    _decoderRecovery?.dispose();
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
    SystemMedia.instance.detach(this);
    _retryTimer?.cancel();
    _autoplays.dispose();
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
                        autoplays: _autoplays,
                        onParty: isOffline || _profileKey == null ? null : _openParty,
                        showPreferences: _showTracks != null,
                        onAudioSelected: _onAudioSelected,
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
