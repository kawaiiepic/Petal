import 'package:cached_network_image/cached_network_image.dart';
import 'package:petal/api/api.dart';
import 'package:petal/utils/thumbnail_url.dart';
import 'package:petal/widgets/media/rating_menu.dart';
import 'package:petal/api/history_actions.dart';
import 'package:petal/widgets/media/media_progress_bar.dart';
import 'package:petal/widgets/media/media_artwork_placeholder.dart';
import 'package:petal/widgets/media/media_artwork.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/api_cache.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:petal/api/library_status.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/models/media_card_target.dart';
import 'package:petal/widgets/media/rating_indicator.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/media_platform.dart';
import 'package:petal/utils/app_notifications.dart';
import 'package:petal/utils/watch_progress.dart';
import 'package:petal/widgets/catalog/hoverable_item.dart';
import 'package:petal/widgets/media/media_platform_badge.dart';
import 'package:petal/widgets/media/media_title_logo.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Shared artwork, title logos, and library menus. Shelves only add extra actions.
class MediaCard extends StatefulWidget {
  final String? imageUrl;
  final Widget? image;
  final String? label;
  final bool showTitleOnArtworkError;
  final String? semanticLabel;
  final Widget? overlay;
  final VoidCallback? onTap;
  final MediaCardTarget? target;
  final List<MenuItem> extraContextItems;
  final bool showDefaultContextMenu;
  final String primaryActionLabel;
  final Orientation orientation;
  final double? progress;
  final bool showProgress;
  final bool isLoading;
  final bool showLogo;
  final Widget? topRightAccessory;

  /// Rows for a single title already name its service in the page header.
  final bool showPlatform;

  /// Anchors the title artwork this far above the bottom edge, as key art,
  /// and falls back to [label] when the title has none.
  final double? titleBottom;

  /// Prefers artwork that already includes the title over [imageUrl] with a
  /// separate logo, when TMDB has some.
  final bool titledArtwork;

  /// Short status in the top left of key art, such as "New".
  final String? badge;
  final String? logoUrl;

  const MediaCard({
    super.key,
    this.imageUrl,
    this.image,
    this.label,
    this.showTitleOnArtworkError = false,
    this.semanticLabel,
    this.overlay,
    this.onTap,
    this.target,
    this.extraContextItems = const [],
    this.showDefaultContextMenu = true,
    this.primaryActionLabel = 'Play',
    this.orientation = Orientation.portrait,
    this.showLogo = true,
    this.topRightAccessory,
    this.showPlatform = true,
    this.titleBottom,
    this.titledArtwork = false,
    this.badge,
    this.isLoading = false,
    this.progress,
    this.showProgress = true,
    this.logoUrl,
  });

  @override
  State<MediaCard> createState() => _MediaCardState();
}

class _MediaCardState extends State<MediaCard> {
  static final _menuUpdates = Listenable.merge([
    UserLibrary.watchlist,
    UserLibrary.pendingWatched,
    BackendCache.watchHistory,
  ]);
  ({bool inWatchlist, bool saving, bool watched})? _menuState;

  Future<int?>? _idFuture;
  Future<String?>? _logo;
  String? _titledUrl;
  bool _titledPending = false;
  Future<MediaPlatform?>? _platform;
  String? _region;
  bool _regionReady = false;
  int? _resolvedId;
  int _generation = 0;
  int? _totalEpisodes;
  Future<void>? _countFuture;

  @override
  void initState() {
    super.initState();
    _load();
    _menuUpdates.addListener(_updateMenu);
    BackendCache.watchHistory.addListener(_resolveProgressTarget);
    BackendCache.continueWatching.addListener(_resolveProgressTarget);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final region =
        Localizations.maybeLocaleOf(context)?.countryCode ??
        View.of(context).platformDispatcher.locale.countryCode;
    if (!_regionReady || _region != region) {
      _region = region;
      _regionReady = true;
      _loadPlatform();
    }
  }

  @override
  void didUpdateWidget(MediaCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target?.tmdbId != widget.target?.tmdbId ||
        oldWidget.target?.imdbId != widget.target?.imdbId ||
        oldWidget.target?.type != widget.target?.type ||
        oldWidget.orientation != widget.orientation ||
        oldWidget.showLogo != widget.showLogo ||
        oldWidget.logoUrl != widget.logoUrl ||
        oldWidget.titledArtwork != widget.titledArtwork ||
        oldWidget.isLoading != widget.isLoading ||
        oldWidget.target?.totalEpisodes != widget.target?.totalEpisodes) {
      _load();
    } else if ((oldWidget.imageUrl?.isNotEmpty ?? false) !=
        (widget.imageUrl?.isNotEmpty ?? false)) {
      _loadPlatform();
    }
  }

  void _load() {
    _generation++;
    _idFuture = null;
    _countFuture = null;
    _totalEpisodes = widget.target?.totalEpisodes;
    _resolvedId = widget.target?.tmdbId;
    _logo = null;
    _titledUrl = null;
    _titledPending = false;
    if (_regionReady) _loadPlatform();
    if (widget.isLoading) return;
    _resolveProgressTarget();
    if (!widget.showLogo || widget.orientation != Orientation.landscape) return;
    if (widget.logoUrl != null) {
      _logo = Future.value(widget.logoUrl);
    } else if (widget.target != null) {
      final type = widget.target!.type;
      _logo = _resolveId().then(
        (id) => id == null ? null : TMDB.titleLogo(id, type),
      );
      if (widget.titledArtwork) _loadTitledArtwork(type);
    }
  }

  Future<void> _loadTitledArtwork(MediaType type) async {
    final generation = _generation;
    _titledPending = true;
    String? url;
    try {
      final id = await _resolveId();
      if (id != null) url = await TMDB.titledBackdrop(id, type);
    } catch (_) {
      // The plain artwork and separate title remain.
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _titledPending = false;
      _titledUrl = url;
    });
  }

  void _titledArtworkFailed(String url) => Future.microtask(() {
    if (mounted && _titledUrl == url) setState(() => _titledUrl = null);
  });

  void _loadPlatform() {
    _platform = null;
    final target = widget.target;
    final region = _region;
    if (widget.isLoading ||
        !widget.showPlatform ||
        target == null ||
        !(widget.imageUrl?.isNotEmpty ?? false) ||
        (target.type == MediaType.movie && region == null) ||
        (target.tmdbId == null &&
            !RegExp(r'^tt\d+$').hasMatch(target.imdbId ?? '')))
      return;
    final generation = _generation;
    _platform = () async {
      try {
        final id = await _resolveId();
        if (!mounted || generation != _generation || id == null || id <= 0)
          return null;
        return await TMDB.mediaPlatform(id, target.type, region: region);
      } catch (_) {
        // Platform artwork is optional; the card remains usable anywhere.
        return null;
      }
    }();
  }

  void _resolveProgressTarget() {
    final target = widget.target;
    if (widget.isLoading || target == null) return;
    if (BackendCache.watchHistory.value.isEmpty &&
        BackendCache.continueWatching.value.isEmpty)
      return;
    if (_resolvedId == null) {
      if (_idFuture == null) _resolveId().catchError((Object _) => null);
      return;
    }
    if (target.type != MediaType.show ||
        _totalEpisodes != null ||
        _countFuture != null)
      return;
    if (!BackendCache.watchHistory.value.any(
      (item) =>
          item.tmdbId == _resolvedId &&
          item.mediaType == target.type &&
          item.episodes.any(
            (episode) => WatchProgress.isWatched(episode.completion),
          ),
    ))
      return;
    final generation = _generation;
    _countFuture = () async {
      try {
        final show = await TMDB.tvShow(_resolvedId!);
        if (mounted && generation == _generation)
          setState(() => _totalEpisodes = show.numberOfEpisodes);
      } catch (_) {
        /* Keep an unknown total unmarked when metadata is unavailable. */
      }
    }();
  }

  @override
  void dispose() {
    BackendCache.watchHistory.removeListener(_resolveProgressTarget);
    BackendCache.continueWatching.removeListener(_resolveProgressTarget);
    _menuUpdates.removeListener(_updateMenu);
    super.dispose();
  }

  Future<int?> _resolveId() {
    final target = widget.target;
    if (target == null) return Future.value(null);
    if (target.tmdbId != null) return Future.value(target.tmdbId);
    final generation = _generation;
    return _idFuture ??= () async {
      try {
        final result = await ApiCache.getTmdbSearch(target.imdbId!);
        final matches = target.type == MediaType.movie
            ? result.movies
            : result.tv;
        final id = matches.firstOrNull?.id;
        if (mounted && generation == _generation) {
          setState(() => _resolvedId = id);
          _resolveProgressTarget();
        }
        return id;
      } catch (_) {
        if (generation == _generation) _idFuture = null;
        rethrow;
      }
    }();
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted)
        AppNotifications.sendNotification(
          const Text('Could not update title'),
          const Text('Please try again.'),
        );
    }
  }

  String get _infoRoute {
    final target = widget.target!;
    final id = _resolvedId;
    return '/${target.type == MediaType.movie ? 'movie' : 'series'}?${id == null ? 'imdb=${Uri.encodeQueryComponent(target.imdbId!)}' : 'tmdb=$id'}';
  }

  void _open() {
    if (widget.onTap != null) {
      widget.onTap!();
      return;
    }
    final target = widget.target;
    if (target == null) return;
    if (_resolvedId != null &&
        (target.type == MediaType.movie || target.isEpisode)) {
      final route = target.type == MediaType.movie
          ? '/streams?movie=$_resolvedId'
          : '/streams?show=$_resolvedId&s=${target.season}&e=${target.episode}';
      context.push(route);
    } else {
      context.push(_infoRoute);
    }
  }

  Future<void> _sources() async {
    final id = await _resolveId();
    if (!mounted || id == null) return;
    final target = widget.target!;
    context.push(
      target.type == MediaType.movie
          ? '/streams?movie=$id'
          : target.isEpisode
          ? '/streams?show=$id&s=${target.season}&e=${target.episode}'
          : _infoRoute,
    );
  }

  bool get _watched {
    final target = widget.target!;
    final id = _resolvedId;
    if (id == null) return false;
    if (!target.isEpisode)
      return UserLibrary.isWatched(
        id,
        target.type,
        totalEpisodes: _totalEpisodes,
      );
    return BackendCache.watchHistory.value
        .where((item) => item.tmdbId == id && item.mediaType == target.type)
        .any(
          (item) => item.episodes.any(
            (episode) =>
                episode.season == target.season &&
                episode.episode == target.episode &&
                WatchProgress.isWatched(episode.completion),
          ),
        );
  }

  Future<void> _libraryAction(Future<void> Function(int id) action) async {
    final profile = BackendApi.profileCacheKey;
    final id = await _resolveId();
    if (id == null || profile == null || profile != BackendApi.profileCacheKey)
      return;
    await action(id);
  }

  Future<void> _toggleWatched(int id) async {
    final profile = BackendApi.profileCacheKey;
    final target = widget.target!;
    if (target.isEpisode) {
      await BackendCache.fetchWatchHistory();
      if (profile != BackendApi.profileCacheKey) return;
      await HistoryActions.setProgress(
        id,
        target.type,
        _watched ? 0 : 1,
        season: target.season,
        episode: target.episode,
      );
      await Future.wait([
        BackendCache.fetchWatchHistory(force: true),
        BackendCache.fetchContinueWatching(),
      ]);
    } else {
      await UserLibrary.toggleWatched(id, target.type, watched: _watched);
    }
  }

  ({bool inWatchlist, bool saving, bool watched})? _readMenuState() {
    final id = _resolvedId;
    final target = widget.target;
    if (widget.isLoading || !widget.showDefaultContextMenu ||
        id == null || target == null) return null;
    return (
      inWatchlist: UserLibrary.isInWatchlist(id, target.type),
      saving: UserLibrary.isChangingWatched(id, target.type),
      watched: _watched,
    );
  }

  void _updateMenu() {
    final next = _readMenuState();
    if (next != _menuState) setState(() => _menuState = next);
  }

  Future<void> _status(int id) async {
    final profile = BackendApi.profileCacheKey;
    if (profile == null || !mounted) return;
    final type = widget.target!.type;
    final current = LibraryStatuses.get(id, type);
    final result = await ios.showCupertinoModalPopup<int>(context: context, builder: (ctx) => ios.CupertinoActionSheet(
      title: Text(widget.label ?? 'Library status'),
      message: Text('${LibraryStatuses.synced.value ? '' : 'Only on this device. '}Your progress and watch history stay saved.'),
      actions: [
        if (current != null) ios.CupertinoActionSheetAction(onPressed: () => Navigator.pop(ctx, -1), child: const Text('Restore to active titles')),
        for (final status in LibraryStatus.values) if (status != current)
          ios.CupertinoActionSheetAction(onPressed: () => Navigator.pop(ctx, status.index), child: Text(status == LibraryStatus.hidden ? 'Remove from Continue Watching' : status.label)),
      ],
      cancelButton: ios.CupertinoActionSheetAction(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
    ));
    if (result != null && profile == BackendApi.profileCacheKey) {
      await LibraryStatuses.set(profile, id, type, result < 0 ? null : LibraryStatus.values[result]);
    }
  }

  List<MenuItem> _contextItems() {
    final target = widget.target;
    final defaults = <MenuItem>[];
    if (widget.showDefaultContextMenu) {
      if (widget.onTap != null || target != null)
        defaults.add(
          MenuButton(
            leading: const Icon(LucideIcons.play),
            child: Text(widget.primaryActionLabel),
            onPressed: (_) => _open(),
          ),
        );
      if (target != null) {
        final inWatchlist = _menuState?.inWatchlist ?? false;
        final saving = _menuState?.saving ?? false;
        defaults.addAll([
          MenuButton(
            leading: const Icon(LucideIcons.server),
            child: const Text('Select Source'),
            onPressed: (_) => _run(_sources),
          ),
          MenuButton(
            leading: const Icon(LucideIcons.info),
            child: const Text('More Info'),
            onPressed: (_) => context.push(_infoRoute),
          ),
          MenuButton(child: const Text('Library status'), onPressed: (_) => _run(() => _libraryAction(_status))),
          MenuButton(
            child: const Text('Manage playback history'),
            onPressed: (_) => context.push('/history'),
          ),
          const MenuDivider(),
          MenuButton(
            leading: Icon(inWatchlist ? LucideIcons.check : LucideIcons.plus),
            child: Text(
              inWatchlist ? 'Remove from Watchlist' : 'Add to Watchlist',
            ),
            onPressed: (_) => _run(
              () => _libraryAction(
                (id) => UserLibrary.toggleWatchlist(
                  id,
                  target.type,
                  name: widget.label,
                ),
              ),
            ),
          ),
          MenuButton(
            leading: const Icon(LucideIcons.check),
            child: Text(
              saving
                  ? 'Saving watch status…'
                  : (_menuState?.watched ?? false)
                  ? 'Mark as Unwatched'
                  : 'Mark as Watched',
            ),
            onPressed: saving
                ? null
                : (_) => _run(() => _libraryAction(_toggleWatched)),
          ),
          MenuButton(
            leading: const Icon(LucideIcons.thumbsUp),
            child: const Text('Rate'),
            onPressed: (_) => _run(
              () => _libraryAction(
                (id) async {
                  if (mounted) await chooseRating(context, id, target.type, widget.label);
                },
              ),
            ),
          ),
        ]);
      }
    }
    return [
      ...defaults,
      if (defaults.isNotEmpty && widget.extraContextItems.isNotEmpty)
        const MenuDivider(),
      ...widget.extraContextItems,
    ];
  }

  List<Widget> _keyArtTitle(double bottom) {
    final title = Text(
      widget.label ?? '',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: Colors.white, fontSize: 19, height: 1.1,
          fontWeight: FontWeight.w800, letterSpacing: -.3),
    );
    return [
      const Positioned.fill(child: DecoratedBox(
        decoration: BoxDecoration(gradient: LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0xB3000000)], stops: [.35, 1],
        )),
      )),
      if (!_titledPending && _titledUrl == null) Positioned(
        left: 12, right: 12, bottom: bottom,
        child: IgnorePointer(child: SizedBox(height: 46, child: Align(
          alignment: Alignment.bottomLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: FutureBuilder<String?>(
              future: _logo,
              builder: (context, snapshot) => switch (snapshot) {
                AsyncSnapshot(:final data?) =>
                  MediaTitleLogo(url: data, alignment: Alignment.bottomLeft),
                AsyncSnapshot(connectionState: ConnectionState.done) => title,
                _ => const SizedBox.shrink(),
              },
            ),
          ),
        ))),
      ),
      if (widget.badge case final badge?)
        Positioned(
          top: 10, left: 10,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0x99000000),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(badge, style: const TextStyle(color: Colors.white,
                  fontSize: 11, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    _menuState = _readMenuState();
    return Semantics(
      label: widget.semanticLabel ?? widget.label,
      button:
          !widget.isLoading &&
          (widget.onTap != null || widget.target != null),
      child: HoverableItem(
        orientation: widget.orientation,
        onTap:
            !widget.isLoading &&
                (widget.onTap != null || widget.target != null)
            ? _open
            : null,
        contextItems: widget.isLoading ? const [] : _contextItems(),
        extraWidget: widget.isLoading
            ? null
            : Stack(
                children: [
                  if (_logo != null && widget.titleBottom != null)
                    ..._keyArtTitle(widget.titleBottom!)
                  else if (_logo != null)
                    Positioned(
                      top: 12,
                      left: 12,
                      right: 12,
                      child: IgnorePointer(
                        child: SizedBox(
                          height: 36,
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxWidth: 140,
                              ),
                              child: FutureBuilder<String?>(
                                future: _logo,
                                builder: (context, snapshot) =>
                                    snapshot.hasData
                                    ? MediaTitleLogo(url: snapshot.data!)
                                    : const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (widget.overlay != null) widget.overlay!,
                  if (widget.showProgress &&
                      (widget.progress != null ||
                          (_resolvedId != null && widget.target != null)))
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: MediaProgressBar(
                        progress: widget.progress,
                        target: widget.target == null
                            ? null
                            : MediaCardTarget(
                                tmdbId: _resolvedId,
                                imdbId: widget.target!.imdbId,
                                type: widget.target!.type,
                                season: widget.target!.season,
                                episode: widget.target!.episode,
                              ),
                      ),
                    ),
                  if (_resolvedId != null && widget.target != null)
                    Positioned(
                      top: widget.titleBottom == null ? 48 : 12,
                      right: 12,
                      child: RatingIndicator(
                        tmdbId: _resolvedId!,
                        type: widget.target!.type,
                      ),
                    ),
                  if (_platform != null || widget.topRightAccessory != null)
                    Positioned(
                      top: widget.titleBottom == null ? 8 : null,
                      bottom: widget.titleBottom == null ? null : 8,
                      right: 8,
                      child: FutureBuilder<MediaPlatform?>(
                        future: _platform,
                        builder: (context, snapshot) {
                          final platform = snapshot.connectionState ==
                                  ConnectionState.done
                              ? snapshot.data
                              : null;
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 6,
                            children: [
                              if (widget.topRightAccessory != null)
                                widget.topRightAccessory!,
                              if (platform != null)
                                SizedBox.square(
                                  dimension: 21,
                                  child: widget.titleBottom == null
                                      ? MediaPlatformBadge(platform: platform)
                                      : ClipOval(child: MediaPlatformBadge(platform: platform)),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ),
        image: widget.isLoading
            ? const MediaArtworkPlaceholder(loading: true)
            : widget.image ??
                  LayoutBuilder(builder: (context, bounds) {
                    // Allow for the hover lift and reuse decodes across similar card sizes.
                    final pixels = bounds.maxWidth * MediaQuery.devicePixelRatioOf(context) * 1.07;
                    final width = pixels.isFinite ? ((pixels / 64).ceil() * 64).clamp(64, 780) : 780;
                    final plain = MediaArtwork(
                      imageUrl: widget.imageUrl,
                      fallbackTitle: widget.showTitleOnArtworkError ? widget.label : null,
                      monogramTitle: widget.showTitleOnArtworkError ? null : widget.label,
                      cacheWidth: width,
                    );
                    final titled = _titledUrl;
                    if (titled == null) return plain;
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        plain,
                        CachedNetworkImage(
                          imageUrl: thumbnailUrl(Api.proxyImage(titled), width),
                          fit: BoxFit.cover,
                          memCacheWidth: width,
                          fadeInDuration: const Duration(milliseconds: 200),
                          placeholder: (_, _) => const SizedBox.shrink(),
                          errorWidget: (_, _, _) => const SizedBox.shrink(),
                          errorListener: (_) => _titledArtworkFailed(titled),
                        ),
                      ],
                    );
                  }),
      ),
    );
  }
}
