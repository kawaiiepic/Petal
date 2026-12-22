import 'package:petal/widgets/profile/party_invitation_title.dart';
import 'package:petal/widgets/profile/social_avatar.dart';
import 'package:petal/widgets/profile/social_section.dart';
import 'package:petal/widgets/ios/petal_status.dart';

import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/party_friends.dart';
import 'package:petal/api/profile_notifications.dart';
import 'package:petal/api/upcoming_releases.dart';
import 'package:petal/api/watch_party.dart';
import 'package:petal/models/social/profile_notification.dart';
import 'package:petal/models/upcoming_item.dart';
import 'package:petal/widgets/profile/notification_activity.dart';

class FriendsPage extends StatelessWidget {
  const FriendsPage({
    super.key,
    this.partyCode,
    this.notificationsOnly = false,
  });
  final String? partyCode;
  final bool notificationsOnly;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: BackendApi.authState,
    builder: (_, _) {
      final profile = BackendApi.authState.selectedProfile?.id;
      final content = profile == null
          ? Center(
              child: Text(
                notificationsOnly
                    ? 'Select a profile to see notifications.'
                    : 'Select a profile to see friends.',
              ),
            )
          : _FriendsList(
              key: ValueKey(profile),
              profile: profile,
              partyCode: partyCode,
              notificationsOnly: notificationsOnly,
            );
      if (notificationsOnly) return content;
      return CupertinoPageScaffold(
        backgroundColor: partyCode == null ? CupertinoColors.transparent : null,
        navigationBar: CupertinoNavigationBar(
          brightness: CupertinoTheme.brightnessOf(context),
          automaticallyImplyLeading: false,
          border: null,
          backgroundColor: CupertinoColors.transparent,
          trailing: partyCode == null
              ? null
              : CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('Done'),
                ),
          middle: Text(partyCode == null ? 'Friends' : 'Invite friends'),
        ),
        child: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: content,
            ),
          ),
        ),
      );
    },
  );
}

class _FriendsList extends StatefulWidget {
  const _FriendsList({
    super.key,
    required this.profile,
    this.partyCode,
    required this.notificationsOnly,
  });
  final String profile;
  final String? partyCode;
  final bool notificationsOnly;
  @override
  State<_FriendsList> createState() => _FriendsListState();
}

class _FriendsListState extends State<_FriendsList> {
  FriendsList? data;
  String? message;
  late final Timer timer;
  bool busy = false;
  int revision = 0;
  int previewRevision = 0;
  bool refreshing = false;
  late Future<List<ProfileNotification>?> _activity;
  late Future<List<UpcomingItem>> _releases;

  @override
  void initState() {
    super.initState();
    if (widget.notificationsOnly) _loadNotifications();
    _refresh();
    timer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (ModalRoute.of(context)?.isCurrent == true && !busy && !refreshing)
        _refresh();
    });
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  void _loadNotifications() {
    _activity = ProfileNotifications.recent(widget.profile);
    final viewer = BackendApi.profileCacheKey;
    _releases = Future.microtask(() async {
      if (viewer == null || viewer != BackendApi.profileCacheKey)
        return <UpcomingItem>[];
      await UpcomingReleases.fetch();
      if (viewer != BackendApi.profileCacheKey) return <UpcomingItem>[];
      final today = DateTime.now();
      return UpcomingReleases.items.value
          .where((item) => item.releasesOn(today))
          .toList();
    });
  }

  void _refreshAll() {
    setState(() {
      previewRevision++;
      if (widget.notificationsOnly) _loadNotifications();
    });
    _refresh();
  }

  Future<void> _refresh() async {
    final request = ++revision;
    refreshing = true;
    try {
      final next = await PartyFriends.load(widget.profile);
      if (mounted && request == revision)
        setState(() {
          data = next;
          message = null;
        });
    } catch (_) {
      if (mounted && request == revision)
        setState(
          () => message = widget.notificationsOnly
              ? 'Could not refresh notifications.'
              : 'Could not refresh friends.',
        );
    } finally {
      if (request == revision) refreshing = false;
    }
  }

  Future<void> _act(Future<void> Function() action) async {
    if (busy) return;
    ++revision;
    refreshing = false;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await action();
      if (mounted) await _refresh();
    } catch (_) {
      if (mounted)
        setState(
          () => message =
              'Could not complete that action. Refresh and try again.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _join(String code) async {
    final destination = await WatchParty.destination(code);
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    context.push(destination.toString());
    await PartyFriends.dismiss(widget.profile, code);
  }

  @override
  Widget build(BuildContext context) {
    final secondary = CupertinoDynamicColor.resolve(
      CupertinoColors.secondaryLabel,
      context,
    );
    final onAccent =
        CupertinoTheme.of(context).primaryColor.computeLuminance() > .25
        ? const Color(0xFF300C1C)
        : CupertinoColors.white;
    final list = data, inviteOnly = widget.partyCode != null;
    final code = list?.hosting;
    final canInvite = code != null && (!inviteOnly || code == widget.partyCode);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        24,
      ),
      children: [
        if (message != null) Text(message!),
        if (list == null && message == null) const CupertinoActivityIndicator(),
        if (list != null) ...[
          if (!inviteOnly && list.invitations.isNotEmpty)
            SocialSection(
              title: 'Party invitations',
              children: [
                for (final invitation in list.invitations)
                  Padding(
                    key: ValueKey(invitation.code),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        SocialAvatar(name: invitation.name),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                invitation.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              PartyInvitationTitle(
                                key: ValueKey((invitation.code, previewRevision)),
                                code: invitation.code,
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 12,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  CupertinoButton.filled(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 22,
                                    ),
                                    onPressed: busy
                                        ? null
                                        : () => _act(
                                            () => _join(invitation.code),
                                          ),
                                    child: Text(
                                      'Join',
                                      style: TextStyle(
                                        color: onAccent,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  CupertinoButton(
                                    padding: EdgeInsets.zero,
                                    onPressed: busy
                                        ? null
                                        : () => _act(
                                            () => PartyFriends.dismiss(
                                              widget.profile,
                                              invitation.code,
                                            ),
                                          ),
                                    child: const Text(
                                      'Dismiss',
                                      semanticsLabel: 'Dismiss invitation',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          if (widget.notificationsOnly && list.invitations.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              child: Text(
                'No new watch-party invitations.',
                textAlign: TextAlign.center,
                style: TextStyle(color: secondary),
              ),
            ),
          if (!widget.notificationsOnly) ...[
            if (list.friends.isEmpty)
              PetalStatus(
                icon: CupertinoIcons.person_2,
                title: 'Find friends',
                message: 'Follow a profile in Search to add them to Friends.',
                action: inviteOnly
                    ? null
                    : CupertinoButton.filled(
                        onPressed: () => context.go('/search'),
                        child: const Text('Search profiles'),
                      ),
              )
            else
              SocialSection(
                title: 'Following',
                children: [
                  for (final friend in list.friends)
                    Padding(
                      key: ValueKey(friend.id),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        spacing: 10,
                        children: [
                          Expanded(
                            child: CupertinoButton(
                              padding: EdgeInsets.zero,
                              alignment: Alignment.centerLeft,
                              onPressed: inviteOnly
                                  ? null
                                  : () => context.push(
                                      '/profile/${Uri.encodeComponent(friend.id)}',
                                    ),
                              child: Row(
                                spacing: 10,
                                children: [
                                  SocialAvatar(
                                    name: friend.name,
                                    avatar: friend.avatar,
                                    size: 40,
                                  ),
                                  Expanded(
                                    child: Text(
                                      friend.name,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w500,
                                        color: CupertinoDynamicColor.resolve(
                                          CupertinoColors.label,
                                          context,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (canInvite)
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed:
                                  busy || list.invited.contains(friend.id)
                                  ? null
                                  : () => _act(
                                      () => PartyFriends.invite(
                                        widget.profile,
                                        code,
                                        friend.id,
                                      ),
                                    ),
                              child: list.invited.contains(friend.id)
                                  ? Text(
                                      'Invited',
                                      style: TextStyle(color: secondary),
                                    )
                                  : const Text('Invite'),
                            )
                          else if (!inviteOnly)
                            const CupertinoListTileChevron(),
                        ],
                      ),
                    ),
                ],
              ),
            if (!canInvite && list.friends.isNotEmpty)
              Text(
                inviteOnly
                    ? 'This party has ended.'
                    : 'Start a watch party in the player to invite friends.',
                textAlign: TextAlign.center,
                style: TextStyle(color: secondary, fontSize: 14),
              ),
            if (!inviteOnly && list.friends.isNotEmpty)
              CupertinoButton(
                onPressed: () => context.push('/search'),
                child: const Text('Find profiles'),
              ),
          ],
        ],
        if (widget.notificationsOnly) ...[
          NotificationActivity(releases: _releases, activity: _activity),
          CupertinoButton(
            onPressed: () => context.push('/settings/appearance'),
            child: const Text('Release notification settings'),
          ),
        ],
        CupertinoButton(
          onPressed: busy ? null : _refreshAll,
          child: const Text('Refresh'),
        ),
      ],
    );
  }
}
