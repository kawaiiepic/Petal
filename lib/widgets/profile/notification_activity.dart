import 'package:petal/widgets/profile/social_section.dart';
import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/social/profile_notification.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/models/upcoming_item.dart';
import 'package:petal/utils/watch_meta.dart';
import 'package:petal/widgets/media/title_metadata_builder.dart';

class NotificationActivity extends StatefulWidget {
  const NotificationActivity({
    super.key,
    required this.releases,
    required this.activity,
  });

  final Future<List<UpcomingItem>> releases;
  final Future<List<ProfileNotification>?> activity;

  @override
  State<NotificationActivity> createState() => _NotificationActivityState();
}

class _NotificationActivityState extends State<NotificationActivity> {
  int _visibleCount = 10;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      FutureBuilder<List<UpcomingItem>>(
        future: widget.releases,
        builder: (context, snapshot) {
          final releases = snapshot.data ?? const <UpcomingItem>[];
          return SocialSection(
            title: 'New releases',
            children: [
              if (releases.isEmpty)
                _status(
                  snapshot,
                  'No tracked releases today.',
                  'Could not load releases.',
                ),
              for (final release in releases)
                CupertinoListTile(
                  backgroundColor: CupertinoColors.transparent,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  leading: const Icon(CupertinoIcons.calendar),
                  title: Text(release.notificationLabel),
                  subtitle: const Text('Released today'),
                  onTap: () => context.push(
                    release.type == MediaType.movie
                        ? '/movie?tmdb=${release.tmdbId}'
                        : '/episode?tmdb=${release.tmdbId}&s=${release.season}&e=${release.episode}',
                  ),
                ),
            ],
          );
        },
      ),
      FutureBuilder<List<ProfileNotification>?>(
        future: widget.activity,
        builder: (context, snapshot) {
          final activity = snapshot.data ?? const <ProfileNotification>[];
          return SocialSection(
            title: 'Recent activity',
            children: [
              if (activity.isEmpty)
                _status(
                  snapshot,
                  snapshot.data == null
                      ? 'Watchlist and follow notifications are not available on this server yet.'
                      : 'No recent watchlist or follow activity.',
                  'Could not load notification activity.',
                ),
              for (final event in activity.take(_visibleCount))
                _activityTile(context, event),
              if (activity.length > _visibleCount)
                CupertinoButton(
                  onPressed: () => setState(() => _visibleCount += 10),
                  child: const Text('Show more activity'),
                ),
            ],
          );
        },
      ),
    ],
  );

  Widget _status(AsyncSnapshot<Object?> snapshot, String empty, String error) =>
      CupertinoListTile(
        backgroundColor: CupertinoColors.transparent,
        padding: const EdgeInsets.symmetric(vertical: 9),
        title: snapshot.connectionState != ConnectionState.done
            ? const Align(
                alignment: Alignment.centerLeft,
                child: CupertinoActivityIndicator(),
              )
            : Text(snapshot.hasError ? error : empty, maxLines: 3),
      );

  Widget _activityTile(BuildContext context, ProfileNotification event) {
    final when = WatchMeta.relative(event.createdAt);
    if (event.kind != ProfileNotificationKind.watchlistAdded) {
      final name = event.profileName ?? 'A profile';
      final profile = event.profileId;
      return CupertinoListTile(
        backgroundColor: CupertinoColors.transparent,
        padding: const EdgeInsets.symmetric(vertical: 9),
        key: ValueKey(event.id),
        leading: const Icon(CupertinoIcons.person_add),
        title: Text(
          event.kind == ProfileNotificationKind.following
              ? 'You followed $name'
              : '$name followed you',
        ),
        subtitle: Text(when),
        onTap: profile == null
            ? null
            : () => context.push('/profile/${Uri.encodeComponent(profile)}'),
      );
    }
    final tmdbId = event.tmdbId;
    final type = event.mediaType;
    if (tmdbId == null || type == null) {
      return CupertinoListTile(
        backgroundColor: CupertinoColors.transparent,
        padding: const EdgeInsets.symmetric(vertical: 9),
        title: const Text('Added to your watchlist'),
        subtitle: Text(when),
      );
    }
    return TitleMetadataBuilder(
      key: ValueKey(event.id),
      tmdbId: tmdbId,
      type: type,
      builder: (context, snapshot) {
        final title = switch (snapshot.data) {
          TmdbMovie(:final title) => title,
          TmdbShow(:final name) => name,
          _ => 'Added to your watchlist',
        };
        return CupertinoListTile(
          backgroundColor: CupertinoColors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 9),
          leading: const Icon(CupertinoIcons.bookmark),
          title: Text(title),
          subtitle: Text('Added to watchlist · $when'),
          onTap: () => context.push(
            '/${type == MediaType.movie ? 'movie' : 'series'}?tmdb=$tmdbId',
          ),
        );
      },
    );
  }
}
