import 'package:petal/models/downloads/download_entry.dart';
import 'package:petal/models/downloads/download_status.dart';
import 'package:petal/widgets/profile/profile_picker_dialog.dart';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:petal/api/api.dart';
import 'package:petal/models/stream_item.dart';
import 'package:petal/api/library_import_session.dart';
import 'package:petal/models/imports/import_source.dart';

import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:dio/dio.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/router/app_router.dart';

import 'qa_adapter.dart';

import 'package:petal/router/petal_links.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:petal/api/offline_progress_sync.dart';
import 'package:petal/api/retired_credentials_cleanup.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/api/query_proxy.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/app/petal_app.dart';
import 'package:petal/theme/app_theme.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:window_manager/window_manager.dart';

void main(List<String> args) async {
  PetalLinks.captureArguments(args);
  WidgetsFlutterBinding.ensureInitialized();
  await LiquidGlassWidgets.initialize(enablePerformanceMonitor: false);
  await clearRetiredCredentials();
  await AppTheme.load();
  await QueryProxy.load();
  await UserLibrary.load();
  await DownloadManager.load();
  await OfflineProgressSync.instance.load();

  final art = (await rootBundle.load('assets/images/qa.jpg')).buffer
      .asUint8List();
  for (final width in ['w342', 'w500', 'w780', 'w1280', 'original']) {
    final url = 'https://image.tmdb.org/t/p/$width/sample.jpg';
    for (final key in [url, Api.proxyImage(url)]) {
      await DefaultCacheManager().putFile(
        key,
        art,
        fileExtension: 'jpg',
        maxAge: const Duration(days: 1),
      );
    }
  }
  var timeout = false;
  BackendApi.dio = Dio()
    ..httpClientAdapter = (RecordingAdapter()
      ..respond = (request) {
        final path = request.uri.path;
        if (timeout && path.startsWith('/track/states/'))
          throw DioException(
            requestOptions: request,
            type: DioExceptionType.receiveTimeout,
          );
        if (path.startsWith('/track/states/')) {
          final now = DateTime.now();
          int when(int ago, int h) =>
              DateTime(
                now.year,
                now.month,
                now.day - ago,
                h,
                35,
              ).millisecondsSinceEpoch ~/
              1000;
          if (Platform.environment['EMPTY'] == 'yes')
            return jsonBody({'result': []});
          return jsonBody({
            'result': [
              for (int i = 1; i <= 4; i++)
                {
                  'media_type': 'movie',
                  'tmdb_id': i,
                  'completion': 1,
                  'updated_at': when(i - 1, 20),
                  'watches': [
                    when(i - 1, 20),
                    when(6 + i, 16),
                    when(27 + i, 19),
                  ],
                },
              {
                'media_type': 'show',
                'tmdb_id': 42,
                'updated_at': when(0, 19),
                'episodes': [
                  for (int i = 1; i <= 6; i++)
                    {
                      'season': 1,
                      'episode': i,
                      'completion': 1,
                      'watches': [when(i % 3, 9 + i)],
                    },
                ],
              },
            ],
          });
        }

        final uri = Uri.parse(
          request.queryParameters['url']?.toString() ?? path,
        );
        if (path == '/admin/registration') return jsonBody({'enabled': true});
        if (path.startsWith('/admin/')) {
          final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
          final suspended =
              request.uri.queryParameters['status'] == 'suspended';
          final items = path == '/admin/users'
              ? [
                  for (int i = 0; i < 4; i++)
                    {
                      'id': 'user-5672-$i',
                      'username': ['alexanderdw', 'hana', 'casey', 'amelia'][i],
                      'full_name': [
                        'Alexander Delacroix-Williams',
                        'Hana Park',
                        'Casey Clark',
                        'Amelia',
                      ][i],
                      'email': i == 0
                          ? 'alexander.delacroix-williams@example.org'
                          : 'person$i@example.org',
                      'profile_count': i + 1,
                      'active_sessions': i,
                      'created_at': now - i * 75321,
                      'last_active_at': i == 0 ? null : now - 60 * i,
                      'is_admin': i == 1 ? 1 : 0,
                      if (suspended) 'suspended_at': now - 3600,
                    },
                ]
              : path == '/admin/audit'
              ? [
                  {
                    'target_username': 'alexanderdw',
                    'actor_username': 'hana',
                    'action': 'view_profile_activity',
                    'reason': 'watchlist',
                    'profile_name': 'Alexander Delacroix-Williams',
                    'created_at': now - 300,
                  },
                ]
              : path.endsWith('/profiles')
              ? [
                  {'name': 'Alexander Delacroix-Williams', 'id': 'p1'},
                  {'name': 'Hana Park', 'id': 'p2'},
                ]
              : request.uri.queryParameters['section'] == 'watchlist'
              ? []
              : [
                  {
                    'media_type': 'episode',
                    'tmdb_id': 42,
                    'episode': 3,
                    'season': 1,
                    'plays': 2,
                    'watches': [now - 120, now - 88888],
                    'updated_at': now,
                    'completion': .64,
                  },
                  {
                    'media_type': 'movie',
                    'tmdb_id': 231,
                    'plays': 1,
                    'completion': 1,
                    'updated_at': now,
                  },
                ];
          return jsonBody({
            'success': true,
            'items': items,
            'total': items.length,
          });
        }
        const names = [
          'The Last Summer',
          'Midnight Harbor',
          'A Small Light',
          'Come Back Soon',
          'Brooklyn',
          'Cold Water',
          'One More Day',
          'Sweet Tooth',
          'The Blue Hour',
          'Star Chasers',
          'The Long Weekend',
          'Northbound',
        ];
        final credits = [
          for (int i = 0; i < names.length; i++)
            {
              'id': i + 1100,
              'poster_path': '/sample.jpg',
              'backdrop_path': '/sample.jpg',
              'media_type': i.isEven ? 'movie' : 'tv',
              'title': names[i],
              'name': names[i],
              'character': ['Amelia', 'Zoe', 'Diana'][i % 3],
              'release_date': '${2026 - i}-04-08',
              'popularity': 100 - i,
            },
        ];
        if (uri.path.startsWith('/person/'))
          return jsonBody({
            'name': 'Alexandra Delacroix-Williams',
            'id': 12,
            'known_for_department': 'Acting',
            'birthday': '1985-01-08',
            'place_of_birth': 'Vancouver, British Columbia, Canada',
            'biography': 'Alexandra is a Canadian stage and screen actor.',
            'combined_credits': {'cast': credits},
          });
        if (uri.path.startsWith('/discover/'))
          return jsonBody({
            'total_pages': 2,
            'results': uri.queryParameters['with_genres'] == '4'
                ? []
                : credits
                      .where((e) => e['media_type'] == uri.pathSegments.last)
                      .toList(),
          });
        if (uri.path.startsWith('/genre/'))
          return jsonBody({
            'genres': [
              for (int i = 0; i < 6; i++)
                {
                  'id': i + 1,
                  'name': [
                    'Drama',
                    'Fantasy',
                    'Action & Adventure',
                    'Thriller',
                    'Comedy',
                    'Science Fiction',
                  ][i],
                },
            ],
          });
        if (uri.path.startsWith('/watch/providers'))
          return jsonBody({
            'results': [
              for (int i = 0; i < 5; i++)
                {
                  'provider_id': i + 1,
                  'provider_name': [
                    'Stream One',
                    'Cinema Channel',
                    'Television Plus',
                    'Watch Now',
                    'Super Pictures',
                  ][i],
                },
            ],
          });
        if (path.startsWith('/social/comments/'))
          return jsonBody({
            'result': [
              for (int i = 0; i < 4; i++)
                {
                  'id': 'c$i',
                  'name': [
                    'Hana Park',
                    'Alexander Delacroix-Williams',
                    'Maya',
                    'Jun Park',
                  ][i],
                  'profile_id': 'p2',
                  'created_at':
                      DateTime.now().millisecondsSinceEpoch ~/ 1000 - i * 4200,
                  'body': [
                    'The score in the final scene was incredible.',
                    'I went back to the first episode after the finale and noticed the painting in the kitchen. It was there the whole time!',
                    'Does anyone know the song that plays over the credits?',
                    'I’ve been looking for it too.',
                  ][i],
                },
            ],
          });
        if (path == '/addons')
          return jsonBody({
            'result': [
              for (final name in ['garden', 'cinema', 'archive'])
                {
                  'id': name,
                  'user_id': 'reader',
                  'manifest_url': 'https://$name.example.org/manifest.json',
                  'resources': ['stream'],
                },
            ],
          });
        final source = request.uri.host.split('.').first;
        final display = {
          'garden': 'Garden',
          'cinema': 'Cinema Library and Community Editions',
          'archive': 'Archive',
        }[source];
        if (path == '/manifest.json')
          return jsonBody({
            'name': display,
            'id': source,
            'resources': ['stream'],
          });
        if (path.startsWith('/stream/'))
          return jsonBody({
            'streams': [
              if (source == 'garden') ...[
                {
                  'name': 'Garden 4K HDR',
                  'title': 'The.Disappearance.of.Eleanor.Birch.2024.2160p.WEB-DL.DDP5.1.Atmos.DV.HDR.H265.mkv\nEnglish • Dolby Atmos • 18.6 GB',
                  'url': 'https://example.org/4k.mkv',
                },
                {
                  'name': 'Garden 1080p',
                  'title': '1080p • English • 3.4 GB',
                  'url': 'https://example.org/hd.mp4',
                },
                {
                  'name': 'Garden 720p',
                  'title': '720p • French • 1.2 GB',
                  'url': 'https://example.org/small.mp4',
                },
              ],
              if (source == 'cinema')
                {
                  'name': '',
                  'title': 'Director’s commentary • English • 2.9 GB',
                  'url': 'https://example.org/movie.mp4',
                },
              if (source == 'archive')
                {
                  'name': 'Watch on Archive',
                  'externalUrl': 'https://example.org/archive',
                },
            ],
          });

        if (uri.path.startsWith('/trending/') ||
            uri.path.startsWith('/search/'))
          return jsonBody({'total_pages': 1, 'results': credits});
        if (path == '/profiles')
          return jsonBody({
            'result': [
              {'id': 'p3', 'name': 'Sam', 'user_id': 'reader', 'created_at': ''},
              {
                'id': 'me',
                'name': 'Mia',
                'user_id': 'reader',
                'created_at': '',
              },
              {
                'id': 'p2',
                'name': 'Alexander Delacroix-Williams',
                'user_id': 'reader',
                'created_at': '',
              },
            ],
          });
        if (path.startsWith('/sync/')) return jsonBody({}, status: 404);
        if (path.startsWith('/track/library/'))
          return jsonBody({
            'result': [
              for (int i = 1; i <= 4; i++)
                {'tmdb_id': i, 'media_type': 'movie', 'rating': 'love'},
            ],
          });
        final ep = {
          'name': 'When the Lights Go Out in Port Angeles',
          'id': 88,
          'season_number': 1,
          'episode_number': 1,
          'runtime': 47,
          'vote_average': 8.4,
          'air_date': '2024-07-18',
          'overview': 'A strange radio call brings Nora home. At the marina, a clue puts the search for her brother on a different course.',
        };
        if (uri.path.contains('/episode/')) return jsonBody(ep);
        if (uri.path.contains('/season/'))
          return jsonBody({
            '_id': 'first',
            'season_number': 1,
            'name': 'Season 1',
            'episodes': [
              ep,
              {
                ...ep,
                'name': 'The Waiting Room',
                'episode_number': 2,
                'id': 89,
              },
            ],
          });
        if (uri.path.startsWith('/movie/') || uri.path.startsWith('/tv/')) {
          final id = int.tryParse(uri.pathSegments[1]) ?? 41;
          if (id == 99) return jsonBody({'id': id, 'title': 'Still Water'});
          return jsonBody({
            'id': id,
            'name': 'The Disappearance of Eleanor Birch',
            'backdrop_path': '/sample.jpg',
            'title': id > 10
                ? 'The Disappearance of Eleanor Birch'
                : [
                    '',
                    'Northbound',
                    'Midnight Harbor',
                    'Long Weekend',
                    'Blue Hour',
                  ][id],
            'imdb_id': 'tt000001',
            'external_ids': {'imdb_id': 'tt000001'},
            'release_date': '2024-07-12',
            'first_air_date': '2024-07-12',
            'runtime': 121,
            'episode_run_time': [47],
            'number_of_seasons': 1,
            'number_of_episodes': 2,
            'seasons': [
              {
                'id': 12,
                'name': 'Season 1',
                'season_number': 1,
                'episode_count': 2,
                'air_date': '2024-07-12',
              },
            ],
            'tagline': 'Some secrets never leave the shore.',
            'overview': 'When her sister disappears, a radio host returns to the coastal town she left behind. A recording from the night of the storm changes everything she remembers about home.',
            'genres': [
              {'id': 18, 'name': 'Drama'},
              {'id': 9648, 'name': 'Mystery'},
            ],
            'vote_average': 8.2,
            'vote_count': 560,
            'original_language': 'en',
            'status': 'Released',
            'origin_country': ['US'],
          });
        }

        if (path.contains('/social/profiles/'))
          return jsonBody({
            'result': {
              'name': 'Alexander Delacroix-Williams',
              'id': 'p2',
              'following': true,
            },
          });
        if (path == '/watch-parties/BBBBBBBBBBBB')
          return jsonBody({'media': 42, 'season': 1, 'episode': 2});
        if (request.uri.path.contains('/watch-parties/friends/'))
          return jsonBody({
            'friends': [
              {'name': 'Hana Park', 'id': 'p1'},
              {
                'name': 'Alexander Delacroix-Williams',
                'id': 'p2',
                'invited': 1,
              },
              {'name': 'Maya', 'id': 'p3'},
            ],
            'invitations': [
              {'name': 'Charlotte Alexandra Diaz', 'code': 'BBBBBBBBBBBB'},
            ],
            'hosting': 'AAAAAAAAAAAA',
          });
        return jsonBody({'result': []});
      });
  BackendApi.authState.setLoggedIn({'id': 'reader', 'is_admin': true});
  BackendApi.authState.setProfile(
    Profile(id: 'me', name: 'Mia', userId: 'reader', createdAt: ''),
  );
  BackendApi.authState.setInitializing(false);
  AppRouter.appRouter.go('/downloads');
  final dir = await getApplicationDocumentsDirectory();
  final movie = File('${dir.path}/test.mp4');
  await movie.writeAsBytes(
    (await rootBundle.load('assets/images/qa.mp4')).buffer.asUint8List(),
  );
  final next = File('${dir.path}/next');
  final ready = File('${dir.path}/ready');
  var previous = '';
  Timer.periodic(const Duration(milliseconds: 300), (_) async {
    if (!next.existsSync()) return;
    final path = next.readAsStringSync().trim();
    if (!path.startsWith('/') || previous == path) return;
    previous = path;
    final route = Uri.parse(path);
    AppTheme.mode.value = route.queryParameters['appearance'] == 'light'
        ? ThemeMode.light
        : ThemeMode.dark;
    final router = AppRouter.appRouter;
    Api.restoreFailed.value = route.path == '/offline';
    BackendApi.authState.setInitializing(route.path == '/offline');
    final task = LibraryImportSession.shared;
    task.clear();
    task.selectSource(ImportSource.auto);
    switch (route.path) {
      case '/settings/admin/profiles':
        router.go(path, extra: {'accountName':'Alexander Delacroix-Williams'});
      case '/settings/playback':
        router.go('/settings/playback');
        await Future<void>.delayed(const Duration(milliseconds: 1000));
        void changeDelay(Element element) {
          final widget = element.widget;
          if (widget is Icon && widget.icon == LucideIcons.plus) {
            final render = element.findRenderObject() as RenderBox;
            final point = render.localToGlobal(render.size.center(Offset.zero));
            WidgetsBinding.instance.handlePointerEvent(PointerDownEvent(pointer: 12, position: point));
            WidgetsBinding.instance.handlePointerEvent(PointerUpEvent(pointer: 12, position: point));
            return;
          }
          element.visitChildren(changeDelay);
        }
        changeDelay(WidgetsBinding.instance.rootElement!);
      case '/switcher':
        router.go('/downloads');
        await Future<void>.delayed(const Duration(milliseconds: 800));
        showProfilePicker(PetalApp.rootNavigatorKey.currentState!.overlay!.context);
      case '/saved':
      case '/downloads':
        await Directory("${dir.path}/downloads").create(recursive: true);
        final sample = await movie.copy('${dir.path}/downloads/test.mp4');
        DownloadManager.items.value = [
          if (route.path == '/downloads') ...[
            DownloadEntry(id: 'paused', title: 'The Disappearance of Eleanor Birch', mediaTitle: 'The Disappearance of Eleanor Birch', episodeTitle: 'The Waiting Room', tmdbId: 42, season: 1, episode: 2, status: DownloadStatus.paused, downloadedBytes: 469000000, totalBytes: 1000000000, progress: .469),
            DownloadEntry(id: 'failed', title: 'Northbound', mediaTitle: 'Northbound', tmdbId: 1, error: 'Download timed out. Try again.', status: DownloadStatus.failed),
          ],
          DownloadEntry(id: 'saved', title: 'Midnight Harbor', mediaTitle: 'Midnight Harbor', tmdbId: 2, status: DownloadStatus.done, path: sample.path, playbackProgress: .46, progress: 1),
        ];
        router.go('/downloads');
      case '/player':
        router.go(
          '/player?media=41',
          extra: StreamItem.localFile(
            path: movie.path,
            title: 'The Disappearance of Eleanor Birch',
          ),
        );
      case '/timeout':
        router.go('/settings/library');
        timeout = true;
        await task.start(
          () async => (
            name: 'watchlist.json',
            read: () async => Uint8List.fromList("[]".codeUnits),
          ),
        );
        timeout = false;
      case '/letterboxd':
        task.selectSource(ImportSource.letterboxd);
        router.go('/trakt-import');
      case '/register':
        router.go('/login');
        await Future<void>.delayed(const Duration(milliseconds: 950));
        void tapLabel(Element element) {
          final widget = element.widget;
          if (widget is Text && widget.data == 'Create an account') {
            final render = element.findRenderObject() as RenderBox;
            final point = render.localToGlobal(render.size.center(Offset.zero));
            WidgetsBinding.instance.handlePointerEvent(
              PointerDownEvent(pointer: 7, position: point),
            );
            WidgetsBinding.instance.handlePointerEvent(
              PointerUpEvent(pointer: 7, position: point),
            );
            return;
          }
          element.visitChildren(tapLabel);
        }
        tapLabel(WidgetsBinding.instance.rootElement!);
      default:
        router.go(path);
    }
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(
      Duration(milliseconds: route.path == '/player' ? 1250 : 1900),
    );
    ready.writeAsStringSync(path);
  });
  MediaKit.ensureInitialized();

  GoRouter.optionURLReflectsImperativeAPIs = true;
  runApp(
    LiquidGlassWidgets.wrap(
      child: const PetalApp(),
      adaptiveQuality: true,
      theme: const GlassThemeData.ios27(),
    ),
  );

  WindowManager.instance.getCurrent()?.titleBarStyle = TitleBarStyle.hidden;
}
