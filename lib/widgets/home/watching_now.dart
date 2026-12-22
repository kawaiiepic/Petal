import 'package:flutter/cupertino.dart';
import 'package:petal/utils/media_formatting.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/backend/backend_cache.dart';

class WatchingNow extends StatelessWidget {
  const WatchingNow({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: BackendCache.sessions,
      builder: (context, sessions, _) {
        final profile = BackendApi.authState.selectedProfile?.id;
        final session = sessions
            .where((s) => s.profileId == profile && s.playbackId != null)
            .firstOrNull;
        // The dock and desktop sidebar already own the local resume control.
        if (session == null) return const SizedBox.shrink();
        final timestamp = MediaFormatting.fmt(
          Duration(seconds: session.position),
        );
        final details = [
          if (session.isShow) 'S${session.season} E${session.episode}',
          session.playing ? 'Playing' : 'Paused',
          if (session.device != null) 'on ${session.device}',
          '· $timestamp',
        ].join(' ');
        return CupertinoListSection.insetGrouped(
          header: const Text('Watching Now'),
          children: [
            CupertinoListTile(
              title: Text(session.title),
              subtitle: Text(details),
              trailing: const Icon(CupertinoIcons.play_circle),
              additionalInfo: const Text('Continue here'),
              onTap: () {
                final uri = Uri(
                  path: '/player',
                  queryParameters: {
                    'media': session.tmdbId.toString(),
                    if (session.isShow) 's': session.season.toString(),
                    if (session.isShow) 'e': session.episode.toString(),
                  },
                );
                context.push(uri.toString(), extra: session);
              },
            ),
          ],
        );
      },
    );
  }
}
