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

  BackendApi.dio = Dio()
    ..httpClientAdapter = (RecordingAdapter()
      ..respond = (request) {
        final path = request.uri.path;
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
            'title': id > 10
                ? 'The Disappearance of Eleanor Birch'
                : [
                    '',
                    'Northbound',
                    'Midnight Harbor',
                    'Long Weekend',
                    'Blue Hour',
                  ][id],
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
  BackendApi.authState.setLoggedIn({'id': 'reader'});
  BackendApi.authState.setProfile(
    Profile(id: 'me', name: 'Mia', userId: 'reader', createdAt: ''),
  );
  BackendApi.authState.setInitializing(false);
  AppRouter.appRouter.go('/downloads');
  final dir = await getApplicationDocumentsDirectory();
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
    AppRouter.appRouter.go(path);
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 1900));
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
