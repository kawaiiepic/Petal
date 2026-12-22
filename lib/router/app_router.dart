import 'package:petal/router/editable_cupertino_page.dart';
import 'package:petal/navigation/navigation_shortcuts.dart';
import 'package:petal/models/watch_session.dart';
import 'package:petal/pages/friends_page.dart';
import 'package:petal/navigation/navbar_slide.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/navigation/navigation_background.dart';
import 'package:flutter/cupertino.dart' show BuildContext, CupertinoPage;
import 'package:petal/pages/petal_catalog_page.dart';
import 'package:petal/router/petal_links.dart';
import 'package:petal/models/library/collection_section.dart';
import 'package:petal/api/retained_player.dart';
import 'package:petal/router/popup_page.dart';
import 'package:petal/widgets/profile/notification_glass_surface.dart';
import 'package:petal/router/episode_sheet_page.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart'
    show Page, Widget, ValueKey;
import 'package:petal/pages/watch_history_page.dart';
import 'package:petal/pages/home_customization_page.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/app/petal_app.dart';
import 'package:petal/models/episode.dart';
import 'package:petal/models/stream_item.dart';
import 'package:petal/navigation/app_navigation.dart';
import 'package:petal/pages/actor_overview_page.dart';
import 'package:petal/pages/addons_page.dart';
import 'package:petal/pages/collection_page.dart';
import 'package:petal/pages/comments_page.dart';
import 'package:petal/pages/dashboard/search_results_page.dart';
import 'package:petal/pages/downloads_page.dart';
import 'package:petal/pages/episode_detail_page.dart';
import 'package:petal/pages/home_page.dart';
import 'package:petal/pages/login_page.dart';
import 'package:petal/pages/movie_overview_page.dart';
import 'package:petal/pages/offline_page.dart';
import 'package:petal/pages/open_source_licenses_page.dart';
import 'package:petal/pages/player/stream_player.dart';
import 'package:petal/pages/public_profile_page.dart';
import 'package:petal/pages/settings_page.dart';
import 'package:petal/pages/admin_page.dart';
import 'package:petal/pages/admin_profile_activity_page.dart';
import 'package:petal/pages/show_overview_page.dart';
import 'package:petal/pages/stats_page.dart';
import 'package:petal/pages/streams_page.dart';
import 'package:petal/pages/trakt_import_page.dart';

NavbarSlide? _slide(GoRouterState state) =>
    NavbarSlide.values.where((slide) => slide.name == state.extra).firstOrNull;

Page<void> _navigationPage(BuildContext context, GoRouterState state, Widget child) {
  final slide = _slide(state);
  if (slide != null) return slide.page(state, child);
  if (!TvLayout.isCompact(context)) {
    return NavbarSlide.fromRight.page(state, child, animateBack: true);
  }
  if (child is SettingsPage && child.category == SettingsCategory.playback) {
    return EditableCupertinoPage(key: state.pageKey, child: NavigationBackground(child: child));
  }
  return CupertinoPage<void>(key: state.pageKey, child: NavigationBackground(child: child));
}

Page<void> _tabPage(GoRouterState state, Widget child) =>
    (_slide(state) ?? NavbarSlide.none).page(state, child);

Widget _desktopBackground(BuildContext context, Widget child) =>
    TvLayout.isCompact(context) ? child : NavigationBackground(child: child);

List<GoRoute> _libraryRoutes() => [
  GoRoute(
    path: '/collection',
    pageBuilder: (context, state) => _navigationPage(context, state, const CollectionPage()),
  ),
  for (final section in CollectionSection.values)
    GoRoute(
      path: section.route,
      pageBuilder: (context, state) => _navigationPage(context, state,
          CollectionPage(key: ValueKey(section), section: section)),
    ),
  GoRoute(
    path: '/history',
    pageBuilder: (context, state) =>
        _navigationPage(context, state, const WatchHistoryPage()),
  ),
  GoRoute(
    path: '/downloads',
    pageBuilder: (context, state) =>
        _navigationPage(context, state, const DownloadsPage()),
  ),
];

GoRoute _searchRoute() => GoRoute(
  path: '/search',
  pageBuilder: (context, state) => _tabPage(state,
      SearchResultsPage(query: state.uri.queryParameters['q'] ?? '', filters: (
        genre: int.tryParse(state.uri.queryParameters['genre'] ?? ''),
        provider: int.tryParse(state.uri.queryParameters['provider'] ?? ''),
      ))),
);

class AppRouter {
  static final appRouter = GoRouter(
    navigatorKey: PetalApp.rootNavigatorKey,
    initialLocation: PetalLinks.initialLocation ?? '/',
    refreshListenable: BackendApi.authState,
    redirect: (context, state) {
      if (state.uri.hasScheme || state.uri.path.startsWith('/open/')) {
        final destination = PetalLinks.destination(state.uri);
        if (destination == null) return '/';
        if (BackendApi.authState.initializing || !BackendApi.authState.loggedIn) {
          PetalLinks.remember(destination);
          return BackendApi.authState.initializing ? '/offline' : '/login';
        }
        return destination;
      }
      final loggingIn = state.matchedLocation == '/login';
      final onOffline = state.matchedLocation == '/offline';
      if (state.matchedLocation == '/player' &&
          int.tryParse(state.uri.queryParameters['media'] ?? '') == null) return '/';

      if (BackendApi.authState.initializing) {
        return onOffline ? null : '/offline';
      }

      if (!BackendApi.authState.loggedIn && !loggingIn) return '/login';

      if (BackendApi.authState.loggedIn && onOffline) {
        return PetalLinks.takePending() ?? '/';
      }
      if (state.uri.path.startsWith('/settings/admin') &&
          !BackendApi.authState.isAdmin) return '/settings';

      return null;
    },
    routes: [
      for (final path in const [
        '/open/discord', '/open/movie/:id', '/open/show/:id',
        '/open/episode/:id/:season/:episode',
      ])
        GoRoute(path: path, redirect: (context, state) =>
          PetalLinks.destination(state.uri) ?? '/'),
      ShellRoute(
        navigatorKey: PetalApp.shellNavigatorKey,
        builder: (context, state, child) =>
            NavigationShortcuts(child: AppNavigation(state: state, child: child)),
        routes: [
          GoRoute(path: '/', pageBuilder: (context, state) => _tabPage(state, const HomePage())),
          ..._libraryRoutes(),
          GoRoute(
            path: '/addons',
            pageBuilder: (context, state) =>
                _navigationPage(context, state, const AddonsPage()),
          ),
          _searchRoute(),
          GoRoute(
            path: '/stats',
            pageBuilder: (context, state) => _navigationPage(context, state, const StatsPage()),
          ),
          GoRoute(
            path: '/petal-catalog',
            pageBuilder: (context, state) => _navigationPage(context, state, PetalCatalogPage(
              providerId: int.tryParse(state.uri.queryParameters['provider'] ?? ''),
              providerName: state.extra is String ? state.extra as String : null,
              initialType: state.uri.queryParameters['type'],
            )),
          ),
          GoRoute(
            path: '/settings',
            pageBuilder: (context, state) =>
                _navigationPage(context, state, const SettingsPage()),
          ),
          for (final category in SettingsCategory.values)
            GoRoute(
              path: category.path,
              onExit: category == SettingsCategory.playback
                  ? SettingsPage.allowPlaybackExit : null,
              pageBuilder: (context, state) =>
                  _navigationPage(context, state, SettingsPage(category: category)),
            ),
          GoRoute(
            path: '/settings/admin',
            pageBuilder: (context, state) =>
                _navigationPage(context, state, const AdminPage()),
          ),
          GoRoute(
            path: '/settings/admin/profiles',
            pageBuilder: (context, state) => _navigationPage(context, state,
              AdminProfileActivityPage(
                userId: state.uri.queryParameters['user'] ?? '',
                accountName: switch (state.extra) {
                  {'accountName': final String name} => name,
                  _ => null,
                },
              )),
          ),
          GoRoute(
            path: '/friends',
            pageBuilder: (context, state) => _navigationPage(context, state, const FriendsPage()),
          ),
          GoRoute(
            path: '/person/:id',
            pageBuilder: (context, state) => _navigationPage(context, state,
              ActorOverviewPage(key: ValueKey('person:${state.pathParameters['id']}'),
                personId: int.parse(state.pathParameters['id']!))),
          ),
          GoRoute(
            path: '/profile/:id',
            pageBuilder: (context, state) => _navigationPage(context, state,
              PublicProfilePage(key: ValueKey('profile:${state.pathParameters['id']}'),
                profileId: state.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/series',
            pageBuilder: (context, state) {
              final tmdbId = state.uri.queryParameters['tmdb'];
              final imdbId = state.uri.queryParameters['imdb'];
              return _navigationPage(
                context,
                state,
                ShowOverviewPage(
                  key: ValueKey('series:${tmdbId ?? imdbId}'),
                  tmdbId: tmdbId != null ? int.tryParse(tmdbId) : null,
                  imdbId: imdbId,
                ),
              );
            },
          ),
          GoRoute(
            path: '/movie',
            pageBuilder: (context, state) {
              final imdbId = state.uri.queryParameters['imdb'];
              final tmdbId = state.uri.queryParameters['tmdb'];
              return _navigationPage(
                context,
                state,
                MovieOverviewPage(
                  key: ValueKey('movie:${tmdbId ?? imdbId}'),
                  tmdbId: tmdbId != null ? int.tryParse(tmdbId) : null,
                  imdbId: imdbId,
                ),
              );
            },
          ),
        ],
      ),
      GoRoute(
        path: '/streams',
        pageBuilder: (context, state) {
          final showId = state.uri.queryParameters['show'];
          final season = state.uri.queryParameters['s'];
          final episode = state.uri.queryParameters['e'];
          final movieId = state.uri.queryParameters['movie'];
          final download = state.uri.queryParameters['download'] == '1';
          return EpisodeSheetPage(
            key: ValueKey((state.pageKey, state.uri)),
            label: 'source picker',
            maxWidth: 620,
            builder: (_) => StreamsPage(
            showId: showId != null ? int.parse(showId) : null,
            episode: (season != null && episode != null)
                ? Episode(
                    seasonNumber: int.parse(season),
                    episodeNumber: int.parse(episode),
                  )
                : null,
            movieId: movieId != null ? int.parse(movieId) : null,
            download: download,
          ));
        },
      ),
      GoRoute(
        path: '/episode',
        pageBuilder: (context, state) {
          final tmdb =
              int.tryParse(state.uri.queryParameters['tmdb'] ?? '') ?? 0;
          final season =
              int.tryParse(state.uri.queryParameters['s'] ?? '') ?? 1;
          final episode =
              int.tryParse(state.uri.queryParameters['e'] ?? '') ?? 1;
          return EpisodeSheetPage(
            key: ValueKey((state.pageKey, state.uri)),
            builder: (controller) => EpisodeDetailPage(
              tmdbId: tmdb,
              season: season,
              episode: episode,
              popup: true,
              scrollController: controller,
            ),
          );
        },
      ),
      GoRoute(
        path: '/comments',
        builder: (context, state) {
          final type = state.uri.queryParameters['type'] ?? 'show';
          final tmdb =
              int.tryParse(state.uri.queryParameters['tmdb'] ?? '') ?? 0;
          final title = state.uri.queryParameters['title'] ?? 'Comments';
          return _desktopBackground(
            context,
            CommentsPage(mediaType: type, tmdbId: tmdb, title: title),
          );
        },
      ),
      GoRoute(
        path: '/trakt-import',
        pageBuilder: (context, state) => _navigationPage(context, state, const TraktImportPage()),
      ),
      GoRoute(
        path: '/licenses',
        builder: (context, state) => _desktopBackground(
          context,
          OpenSourceLicensesPage(
            applicationName: state.uri.queryParameters['name'] ?? 'Petal',
            applicationVersion: state.uri.queryParameters['version'] ?? '',
          ),
        ),
      ),
      GoRoute(
        path: '/notifications',
        pageBuilder: (context, state) => PopupPage(
          key: state.pageKey,
          title: 'Notifications',
          maxWidth: 560,
          maxHeight: 640,
          surfaceBuilder: (child) => NotificationGlassSurface(radius: 22, child: child),
          child: const FriendsPage(notificationsOnly: true),
        ),
      ),
      GoRoute(
        path: '/home-layout',
        pageBuilder: (context, state) => PopupPage(
          key: state.pageKey,
          title: 'Customize Home',
          maxWidth: 620,
          surfaceBuilder: (child) => NotificationGlassSurface(radius: 22, child: child),
          child: const HomeCustomizationPage(popup: true),
        ),
      ),
      GoRoute(path: '/offline', builder: (context, state) => OfflinePage()),
      GoRoute(path: '/login', builder: (context, state) => LoginPage()),
      GoRoute(
        parentNavigatorKey: PetalApp.rootNavigatorKey,
        path: '/player',
        builder: (context, state) {
          final mediaId = state.uri.queryParameters['media'];
          final season = state.uri.queryParameters['s'];
          final episode = state.uri.queryParameters['e'];
          final progress = state.uri.queryParameters['p'];
          final extra = state.extra;
          final retained = extra is RetainedMedia ? extra : null;
          final streamItem = extra is StreamItem ? extra : retained?.source;
          return StreamPlayer(
            key: state.pageKey,
            mediaId: int.parse(mediaId ?? '0'),
            resumeMedia: retained,
            partyCode: state.uri.queryParameters['party'],
            handoff: extra is WatchSession ? extra.playbackId : null,
            episode: (season != null && episode != null)
                ? Episode(
                    seasonNumber: int.parse(season),
                    episodeNumber: int.parse(episode),
                  )
                : null,
            progress: progress != null ? double.parse(progress) : null,
            stream: streamItem,
          );
        },
      ),
    ],
  );
}
