import 'package:petal/api/retained_player.dart';
import 'package:petal/models/playback_item.dart';
import 'package:petal/models/stream_item.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/models/watch_session.dart';
import 'package:petal/widgets/home/watching_now.dart';

void main() {
  testWidgets('only this profile can continue a remote episode', (
    tester,
  ) async {
    BackendApi.authState.setLoggedIn({'id': 'owner'});
    BackendApi.authState.setProfile(
      Profile(id: 'me', userId: 'owner', name: 'Me', createdAt: ''),
    );
    final session = WatchSession(
      profileId: 'me',
      tmdbId: 17,
      mediaType: 'show',
      title: 'Example',
      season: 2,
      episode: 3,
      position: 73,
      duration: 1800,
      lastSeen: DateTime.now().millisecondsSinceEpoch,
      playbackId: 'session',
      device: 'iOS',
    );
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const CupertinoPageScaffold(child: WatchingNow()),
        ),
        GoRoute(
          path: '/player',
          builder: (_, state) => Text(
            '${state.uri.query} ${(state.extra as WatchSession).playbackId}',
          ),
        ),
      ],
    );
    addTearDown(() {
      router.dispose();
      BackendCache.sessions.value = [];
      BackendApi.authState.setLoggedIn(null);
    });
    final source = StreamItem.localFile(path: '/sample.mp4', title: 'My movie');
    RetainedPlayer.instance.available.value = RetainedMedia(
      item: PlaybackItem(mediaId: 12, stream: source),
      source: source,
      profileKey: BackendApi.profileCacheKey,
    );
    addTearDown(() => RetainedPlayer.instance.available.value = null);
    BackendCache.sessions.value = [
      WatchSession.fromJson({
        ...session.toJson(),
        'profileId': 'someoneElse',
        'playbackId': 'remote',
      }),
    ];
    await tester.pumpWidget(CupertinoApp.router(routerConfig: router));
    expect(find.text('Watching Now'), findsNothing);
    BackendCache.sessions.value = [session];
    await tester.pumpAndSettle();
    expect(find.textContaining('1:13'), findsOneWidget);
    await tester.tap(find.text('Continue here'));
    await tester.pumpAndSettle();
    expect(find.text('media=17&s=2&e=3 session'), findsOneWidget);
  });
}
