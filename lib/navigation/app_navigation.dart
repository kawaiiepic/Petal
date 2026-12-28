import 'package:petal/navigation/home_feed_scroll.dart';
import 'package:petal/navigation/navbar_slide.dart';
import 'package:petal/navigation/navigation_background.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:petal/api/retained_player.dart';
import 'package:petal/navigation/retained_player_button.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/app/petal_app.dart';
import 'package:petal/models/library/collection_section.dart';
import 'package:petal/navigation/desktop_media_tabs.dart';
import 'package:petal/navigation/desktop_tv_shell.dart';
import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class AppNavigation extends StatefulWidget {
  final Widget child;
  final GoRouterState state;

  const AppNavigation({super.key, required this.child, required this.state});

  @override
  State<AppNavigation> createState() => _AppNavigationState();
}

class _AppNavigationState extends State<AppNavigation> {
  final _homeScroll = ScrollController();
  DockDestination _lastDestination = DockDestination.home;
  bool _miniCollapsed = false;
  double _scrollTravel = 0;
  ScrollDirection _scrollDirection = ScrollDirection.idle;

  bool _onMiniScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical ||
        RetainedPlayer.instance.available.value == null) return false;
    if (notification is ScrollEndNotification) {
      _scrollTravel = 0;
      _scrollDirection = ScrollDirection.idle;
      return false;
    }
    if (notification is! ScrollUpdateNotification) return false;
    final delta = notification.scrollDelta ?? 0;
    if (delta == 0 || notification.metrics.outOfRange) return false;
    if (notification.metrics.pixels <= notification.metrics.minScrollExtent + 2) {
      _scrollTravel = 0;
      if (_miniCollapsed) setState(() => _miniCollapsed = false);
      return false;
    }
    final direction = delta > 0 ? ScrollDirection.reverse : ScrollDirection.forward;
    if (_scrollDirection != direction) {
      _scrollDirection = direction;
      _scrollTravel = 0;
    }
    _scrollTravel += delta.abs();
    if (_scrollTravel >= 24) {
      final collapsed = direction == ScrollDirection.reverse;
      if (_miniCollapsed != collapsed) setState(() => _miniCollapsed = collapsed);
      _scrollTravel = 0;
    }
    return false;
  }

  @override
  void didUpdateWidget(covariant AppNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.uri.path != widget.state.uri.path) {
      _miniCollapsed = false;
      _scrollTravel = 0;
      _scrollDirection = ScrollDirection.idle;
    }
  }

  Widget _compactDockAction(IconData icon, String label, {VoidCallback? onTap}) => glass.GlassButton(
    label: label,
    icon: Icon(icon, size: 24, color: Theme.of(context).colorScheme.primary),
    onTap: onTap ?? () => setState(() {
      _miniCollapsed = false;
      _scrollTravel = 0;
      _scrollDirection = ScrollDirection.idle;
    }),
    width: 58, height: 58,
    useOwnLayer: true,
    shape: const glass.LiquidOval(),
    style: glass.GlassButtonStyle.filled,
    stretch: .15,
  );

  @override
  void dispose() {
    _homeScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);
    final currentUri = widget.state.uri;
    final location = currentUri.path;
    final home = location == '/';
    final search = location == '/search';
    final overview = location == '/series' || location == '/movie' ||
        location.startsWith('/person/') || location.startsWith('/profile/');
    final selectedDestination = DockDestination.values.firstWhere(
      (destination) => destination.path == location,
      orElse: () => location.startsWith('/collection/') || location == '/history'
          ? DockDestination.collection : _lastDestination,
    );
    _lastDestination = selectedDestination;
    final hasQuery = currentUri.queryParameters['q']?.isNotEmpty ?? false;
    final dockVisible = MediaQuery.viewInsetsOf(context).bottom == 0;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    void navigate(String path) {
      if (home && path == '/') {
        setState(() {
          _miniCollapsed = false;
          _scrollTravel = 0;
          _scrollDirection = ScrollDirection.idle;
        });
        for (final position in _homeScroll.positions.toList()) {
          if (MediaQuery.disableAnimationsOf(context)) {
            position.jumpTo(position.minScrollExtent);
            continue;
          }
          position.animateTo(position.minScrollExtent,
            duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
        }
        return;
      }
      if (path != currentUri.toString() || (search && hasQuery)) {
        final compact = TvLayout.isCompact(context);
        final tabs = DesktopMediaTabs.pinned.value.map((tab) => tab.route);
        final paths = compact
            ? DockDestination.values.map((tab) => tab.path).toList()
            : [
                '/search', '/', ...tabs,
                if ((location == '/movie' || location == '/series') &&
                    !tabs.contains(currentUri.toString())) currentUri.toString(),
                '/collection',
                for (final section in CollectionSection.values) section.route,
                '/history', '/downloads',
              ];
        int indexOf(Uri uri) => paths.indexOf(
          !compact && (uri.path == '/movie' || uri.path == '/series')
              ? uri.toString()
              : uri.path,
        );
        final current = compact ? -1 : indexOf(currentUri);
        final from = current < 0 ? paths.indexOf(selectedDestination.path) : current;
        final to = indexOf(Uri.parse(path));
        final slide = to < 0 || from == to || MediaQuery.disableAnimationsOf(context)
            ? NavbarSlide.none : to > from ? NavbarSlide.fromRight : NavbarSlide.fromLeft;
        router.go(path, extra: slide.name);
      }
    }

    return ValueListenableBuilder(
      valueListenable: RetainedPlayer.instance.available,
      builder: (context, retained, _) {
      final miniVisible = retained != null && dockVisible;
      final collapsed = miniVisible && _miniCollapsed;
      final clearance = DockClearance.calculate(visible: dockVisible,
        safeBottom: bottomInset, miniExpanded: miniVisible && !collapsed);
      return RefreshTrigger(
      key: PetalApp.refreshTriggerKey,
      onRefresh: () async {
        await Future.wait([
          BackendCache.fetchContinueWatching(force: true),
          BackendCache.fetchWatchHistory(force: true),
          UserLibrary.load(force: true),
        ]);
      },
      child: Scaffold(
        child: !TvLayout.isCompact(context)
            ? SafeArea(
                child: DesktopTvShell(
                  location: currentUri.toString(),
                  onNavigate: navigate,
                  child: HomeFeedScroll(controller: _homeScroll, child: widget.child),
                ),
              )
            : NavigationBackground(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NotificationListener<ScrollNotification>(
                      onNotification: _onMiniScroll,
                      child: DockClearance(
                        bottom: clearance,
                        child: Padding(
                          // Home and Search reserve space in their scroll views.
                          padding: EdgeInsets.only(
                            bottom: !home && !search && !overview && dockVisible
                                ? clearance
                                : 0,
                          ),
                          // Keep the shell Navigator at the same position when
                          // switching tabs, including during a route transition.
                          child: HomeFeedScroll(
                            controller: _homeScroll,
                            child: widget.child,
                          ),
                        ),
                      ),
                    ),
                    if (dockVisible)
                      Positioned(
                        left: 12, right: 12, bottom: bottomInset + 8,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: AnimatedSize(
                              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 320),
                              curve: Curves.easeInOutCubic,
                              alignment: Alignment.bottomCenter,
                              child: AnimatedSwitcher(
                                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                transitionBuilder: (child, animation) => FadeTransition(
                                  opacity: animation,
                                  child: SlideTransition(
                                    position: Tween<Offset>(begin: const Offset(0, .14),
                                      end: Offset.zero).animate(animation),
                                    child: child,
                                  ),
                                ),
                                child: collapsed
                                  ? Row(key: const ValueKey('compact-dock'), children: [
                                      _compactDockAction(
                                        home ? selectedDestination.icon : LucideIcons.chevronUp,
                                        home ? 'Scroll Home to top' : 'Show navigation tabs',
                                        onTap: home ? () => navigate('/') : null,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(child: RetainedPlayerButton(
                                        media: retained, mobile: true, collapsed: true)),
                                      const SizedBox(width: 8),
                                      _compactDockAction(DockDestination.search.icon, 'Search', onTap: () {
                                        setState(() => _miniCollapsed = false);
                                        navigate('/search');
                                      }),
                                    ])
                                  : Column(key: const ValueKey('expanded-dock'),
                                      mainAxisSize: MainAxisSize.min, children: [
                                        if (miniVisible) ...[
                                          Padding(padding: const EdgeInsets.symmetric(horizontal: 4),
                                            child: RetainedPlayerButton(media: retained, mobile: true)),
                                          const SizedBox(height: 6),
                                        ],
                                        IosNavigationDock(
                                          selectedDestination: selectedDestination,
                                          onSelected: (destination) => navigate(destination.path),
                                        ),
                                      ]),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
    });
  }
}
