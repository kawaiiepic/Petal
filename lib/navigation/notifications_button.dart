import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart' show showModalBottomSheet;
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/profile_notifications.dart';
import 'package:petal/api/social_api.dart';
import 'package:petal/api/upcoming_releases.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/social/profile_notification.dart';
import 'package:petal/models/social/social_profile.dart';
import 'package:petal/models/upcoming_item.dart';
import 'package:petal/utils/watch_meta.dart';
import 'package:petal/widgets/profile/notification_glass_surface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class NotificationsButton extends StatelessWidget {
  const NotificationsButton({super.key, this.color, this.desktop = false});

  final Color? color;
  final bool desktop;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: BackendApi.authState,
    builder: (_, _) => _Bell(
      key: ValueKey(BackendApi.profileCacheKey),
      scope: BackendApi.profileCacheKey,
      profile: BackendApi.authState.selectedProfile?.id,
      desktop: desktop,
      color: color,
    ),
  );
}

typedef _Entry = ({
  String id,
  String? name,
  String label,
  String detail,
  String? route,
  String? playRoute,
  String? follower,
  DateTime date,
  IconData icon,
  Color color,
  bool roundAvatar,
});
typedef _Feed = ({List<_Entry> entries, Set<String> read, bool failed});

class _Bell extends StatefulWidget {
  const _Bell({
    super.key,
    this.scope,
    this.profile,
    this.color,
    required this.desktop,
  });

  final String? scope, profile;
  final Color? color;
  final bool desktop;

  @override
  State<_Bell> createState() => _BellState();
}

class _BellState extends State<_Bell> {
  late Future<_Feed> _future = _load();
  final _justRead = ValueNotifier<Set<String>>({});

  // Keep the existing storage key so upgrading retains desktop read history.
  String get _readKey => 'desktopNotificationsRead:${widget.scope}';

  Future<_Feed> _load() async {
    final profile = widget.profile;
    if (profile == null)
      return (entries: <_Entry>[], read: <String>{}, failed: false);
    final activity = ProfileNotifications.recent(profile)
        .then((items) => (items ?? []).map(_social).toList());
    final releases = Future(() async {
      if (widget.scope != BackendApi.profileCacheKey) return <_Entry>[];
      await UpcomingReleases.fetch();
      if (widget.scope != BackendApi.profileCacheKey) return <_Entry>[];
      final today = DateTime.now();
      return UpcomingReleases.items.value
          .where((e) => e.releasesOn(today))
          .map(_release)
          .toList();
    });
    var failed = false;
    final sources = await Future.wait(
      [activity, releases].map(
        (source) => source.catchError((Object _) {
          failed = true;
          return <_Entry>[];
        }),
      ),
    );
    final entries = sources.expand((source) => source).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final prefs = await SharedPreferences.getInstance();
    return (
      entries: entries,
      read: (prefs.getStringList(_readKey) ?? []).toSet(),
      failed: failed,
    );
  }

  @override
  void dispose() {
    _justRead.dispose();
    super.dispose();
  }

  void _mark(Iterable<String> ids, Set<String> read) {
    if (!mounted) return;
    final next = _justRead.value = {...ids, ..._justRead.value};
    final key = _readKey;
    SharedPreferences.getInstance().then(
      (prefs) =>
          prefs.setStringList(key, {...next, ...read}.take(500).toList()),
    );
  }

  void _open() {
    final router = GoRouter.of(context);
    final colors = Theme.of(context).colorScheme;
    final desktop = widget.desktop;
    final hasProfile = widget.profile != null;
    final request = _load();
    setState(() {
      _future = request;
    });

    Widget panel(BuildContext overlay) => _Panel(
      colors: colors,
      desktop: desktop,
      hasProfile: hasProfile,
      request: request,
      justRead: _justRead,
      mark: _mark,
      open: (route) {
        Navigator.of(overlay).pop();
        router.push(route);
      },
    );
    if (desktop) {
      showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Close notifications',
        barrierColor: Colors.transparent,
        transitionDuration: const Duration(milliseconds: 120),
        pageBuilder: (overlay, _, _) => SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 74, 24, 16),
          child: Align(
            alignment: Alignment.topRight,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 382, maxHeight: 454),
              child: panel(overlay),
            ),
          ),
        ),
      );
    } else {
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: false,
        barrierColor: const Color(0x99000000),
        backgroundColor: Colors.transparent,
        constraints: const BoxConstraints(maxWidth: 560),
        builder: (overlay) => SafeArea(
          minimum: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(overlay).height * .72,
            ),
            child: panel(overlay),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FutureBuilder(
      future: _future,
      builder: (context, snapshot) => ValueListenableBuilder(
        valueListenable: _justRead,
        builder: (context, justRead, _) {
          final read = {...?snapshot.data?.read, ...justRead};
          final unread =
              snapshot.data?.entries
                  .where((e) => !read.contains(e.id))
                  .length ??
              0;
          return Tooltip(
            tooltip: (_) => const Text('Notifications'),
            child: ios.CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: _open,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  SizedBox.square(
                    dimension: widget.desktop ? 46 : 44,
                    child: Icon(
                      LucideIcons.bell,
                      size: 20,
                      color: widget.color ?? colors.foreground,
                      semanticLabel: 'Notifications',
                    ),
                  ),
                  if (unread > 0)
                    Positioned(
                      top: -2,
                      right: -2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xffb81e52),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '$unread',
                          semanticsLabel: '$unread unread notifications',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.colors,
    required this.desktop,
    required this.hasProfile,
    required this.request,
    required this.justRead,
    required this.mark,
    required this.open,
  });

  final ColorScheme colors;
  final bool desktop, hasProfile;
  final Future<_Feed> request;
  final ValueListenable<Set<String>> justRead;
  final void Function(Iterable<String>, Set<String>) mark;
  final ValueChanged<String> open;

  @override
  Widget build(BuildContext context) {
    return NotificationGlassSurface(
      radius: desktop ? 16 : 27,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: colors.popoverForeground),
        child: FutureBuilder(
          future: request,
          builder: (context, snapshot) => ValueListenableBuilder(
            valueListenable: justRead,
            builder: (context, justRead, _) {
              final all = snapshot.data?.entries ?? const <_Entry>[];
              final read = {...?snapshot.data?.read, ...justRead};
              final fresh = all.where((e) => !read.contains(e.id)).toList();
              final earlier = all.where((e) => read.contains(e.id)).toList();
              Widget row(_Entry e) => _NotificationRow(
                key: ValueKey(e.id),
                entry: e,
                unread: !read.contains(e.id),
                desktop: desktop,
                colors: colors,
                mark: () => mark([e.id], read),
                open: open,
              );
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, desktop ? 10 : 12, 12, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Notifications',
                            style: TextStyle(
                              fontSize: desktop ? 17 : 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        ios.CupertinoButton(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          foregroundColor: const Color(0xff75b4ff),
                          onPressed: fresh.isEmpty
                              ? null
                              : () => mark(fresh.map((e) => e.id), read),
                          child: const Text(
                            'Mark all as read',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (all.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: snapshot.connectionState != ConnectionState.done
                          ? const ios.CupertinoActivityIndicator()
                          : Text(
                              !hasProfile
                                  ? 'Select a profile to see notifications.'
                                  : snapshot.hasError ||
                                        snapshot.data?.failed == true
                                  ? 'Could not load notifications.'
                                  : 'No notifications yet.',
                            ),
                    )
                  else
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.only(bottom: 8),
                        children: desktop
                            ? all.map(row).toList()
                            : [
                                if (fresh.isNotEmpty) ...[
                                  _section('New'),
                                  ...fresh.map(row),
                                ],
                                if (earlier.isNotEmpty) ...[
                                  _section('Earlier'),
                                  ...earlier.map(row),
                                ],
                              ],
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

  Widget _section(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
    child: Semantics(
      header: true,
      child: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: colors.mutedForeground,
        ),
      ),
    ),
  );
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({
    super.key,
    required this.entry,
    required this.unread,
    required this.desktop,
    required this.colors,
    required this.mark,
    required this.open,
  });

  final _Entry entry;
  final bool unread, desktop;
  final ColorScheme colors;
  final VoidCallback mark;
  final ValueChanged<String> open;

  void _activate(String? route) {
    mark();
    if (route != null) open(route);
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: colors.border)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        spacing: 10,
        children: [
          Expanded(
            child: ios.CupertinoButton(
              padding: const EdgeInsets.symmetric(vertical: 2),
              foregroundColor: colors.popoverForeground,
              onPressed: () => _activate(entry.route),
              child: Row(
                spacing: 12,
                children: [
                  Container(
                    alignment: Alignment.center,
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: entry.color,
                      borderRadius: BorderRadius.circular(
                        entry.roundAvatar ? 20 : 9,
                      ),
                    ),
                    child: !desktop && (entry.name?.trim().isNotEmpty ?? false)
                        ? Text(
                            entry.name!.trim().characters.first.toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : Icon(entry.icon, size: 19, color: Colors.white),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.label,
                          maxLines: desktop ? 2 : 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14),
                        ),
                        Text(
                          entry.detail,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!desktop) _action(),
          if (unread)
            Semantics(
              label: 'Unread',
              child: const Icon(
                ios.CupertinoIcons.circle_fill,
                size: 8,
                color: Color(0xff59a9ff),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _action() {
    if (entry.playRoute case final route?) {
      return _NotificationAction(
        colors: colors,
        label: 'Play',
        onPressed: () => _activate(route),
      );
    }
    if (entry.follower case final id?) {
      return _FollowBack(
        id: id,
        colors: colors,
        mark: mark,
        view: () => _activate(entry.route),
      );
    }
    if (entry.route case final route?) {
      return _NotificationAction(
        colors: colors,
        label: 'View',
        onPressed: () => _activate(route),
      );
    }
    return const SizedBox.shrink();
  }
}

class _NotificationAction extends StatelessWidget {
  const _NotificationAction({
    required this.colors,
    required this.label,
    this.onPressed,
  });

  final ColorScheme colors;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => ios.CupertinoButton(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    borderRadius: BorderRadius.circular(24),
    color: colors.muted,
    disabledColor: colors.muted,
    foregroundColor: colors.popoverForeground,
    onPressed: onPressed,
    child: Text(
      label,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
    ),
  );
}

class _FollowBack extends StatefulWidget {
  const _FollowBack({
    required this.id,
    required this.colors,
    required this.mark,
    required this.view,
  });

  final String id;
  final ColorScheme colors;
  final VoidCallback mark, view;

  @override
  State<_FollowBack> createState() => _FollowBackState();
}

class _FollowBackState extends State<_FollowBack> {
  late final Future<SocialProfile?> _profile = SocialApi.profile(widget.id);
  final _scope = BackendApi.profileCacheKey;
  bool _busy = false;

  Future<void> _follow() async {
    if (_scope == null || _scope != BackendApi.profileCacheKey) return;
    setState(() => _busy = true);
    try {
      await SocialApi.setFollowing(widget.id, true);
      if (mounted && _scope == BackendApi.profileCacheKey) widget.mark();
    } catch (_) {
      if (mounted)
        showToast(
          context: context,
          builder: (_, _) =>
              const Text('Could not follow this profile. Try again.'),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _profile,
    builder: (context, snapshot) => ListenableBuilder(
      listenable: SocialApi.followUpdates,
      builder: (context, _) {
        final profile = snapshot.data;
        final canFollow = profile != null && !SocialApi.isFollowing(profile);
        return _NotificationAction(
          colors: widget.colors,
          label: canFollow ? 'Follow back' : 'View',
          onPressed: _busy
              ? null
              : canFollow
              ? _follow
              : widget.view,
        );
      },
    ),
  );
}

_Entry _release(UpcomingItem item) {
  final movie = item.type == MediaType.movie;
  final episode = '&s=${item.season}&e=${item.episode}';
  return (
    id: 'release:${item.releaseKey}:${item.airDate.toIso8601String().split('T').first}',
    name: item.showName,
    label: item.notificationLabel,
    detail: 'Released today',
    date: item.airDate,
    route: movie
        ? '/movie?tmdb=${item.tmdbId}'
        : '/episode?tmdb=${item.tmdbId}$episode',
    playRoute: '/player?media=${item.tmdbId}${movie ? '' : episode}',
    follower: null,
    roundAvatar: false,
    icon: LucideIcons.calendar,
    color: const Color(0xff33576f),
  );
}

_Entry _social(ProfileNotification event) {
  final name = event.profileName ?? 'A profile';
  final watchlist = event.kind == ProfileNotificationKind.watchlistAdded;
  return (
    id: 'activity:${event.id}',
    name: event.profileName,
    label: switch (event.kind) {
      ProfileNotificationKind.watchlistAdded => 'Added to your watchlist',
      ProfileNotificationKind.newFollower => '$name started following you',
      ProfileNotificationKind.following => 'You followed $name',
    },
    detail: WatchMeta.relative(event.createdAt),
    date: event.createdAt,
    route: watchlist
        ? (event.tmdbId == null || event.mediaType == null
              ? null
              : '/${event.mediaType == MediaType.movie ? 'movie' : 'series'}?tmdb=${event.tmdbId}')
        : (event.profileId == null
              ? null
              : '/profile/${Uri.encodeComponent(event.profileId!)}'),
    playRoute: null,
    follower: event.kind == ProfileNotificationKind.newFollower
        ? event.profileId
        : null,
    roundAvatar: !watchlist,
    icon: watchlist ? LucideIcons.bookmark : LucideIcons.userPlus,
    color: watchlist ? const Color(0xff206b5e) : const Color(0xff663b99),
  );
}
