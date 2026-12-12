class WatchSession {
  final String profileId;
  final String? playbackId, device;
  final int tmdbId;
  final String mediaType; // 'movie' | 'show'
  final String title;
  final String? episodeTitle;
  final int? season;
  final int? episode;
  final int position;
  final int duration;
  final int lastSeen;
  final bool playing;

  const WatchSession({
    required this.profileId,
    this.playbackId, this.device,
    required this.tmdbId,
    required this.mediaType,
    required this.title,
    this.episodeTitle,
    this.season,
    this.episode,
    required this.position,
    required this.duration,
    required this.lastSeen,
    this.playing = true,
  });

  factory WatchSession.fromJson(Map<String, dynamic> json) {
    return WatchSession(
      playbackId: json['playbackId'] as String?, device: json['device'] as String?,
      profileId: json['profileId'] as String,
      tmdbId: json['tmdbId'] as int,
      mediaType: json['mediaType'] as String,
      title: json['title'] as String,
      episodeTitle: json['episodeTitle'] as String?,
      season: json['season'] as int?,
      episode: json['episode'] as int?,
      position: json['position'] as int,
      duration: json['duration'] as int,
      lastSeen: json['lastSeen'] as int,
      playing: json['playing'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
    'profileId': profileId,
    if (playbackId != null) 'playbackId': playbackId,
    if (device != null) 'device': device,
    'tmdbId': tmdbId,
    'mediaType': mediaType,
    'title': title,
    'episodeTitle': episodeTitle,
    'season': season,
    'episode': episode,
    'position': position,
    'duration': duration,
    'lastSeen': lastSeen,
    'playing': playing,
  };

  double get progress => duration > 0 ? position / duration : 0.0;

  bool get isShow => mediaType == 'show';
}
