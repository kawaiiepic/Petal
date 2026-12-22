import 'package:petal/api/api.dart';
import 'package:petal/widgets/ios/petal_status.dart';
import 'package:petal/widgets/ios/petal_filters.dart';
import 'package:petal/widgets/media/poster_card_shelf.dart';
import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/widgets/profile/currently_watching.dart';
import 'package:petal/widgets/profile/social_avatar.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/social_api.dart';
import 'package:petal/models/social/social_profile.dart';
import 'package:petal/models/watch_history/watch_history_item.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/utils/group_watch_history.dart';
import 'package:petal/utils/history_timeline.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/widgets/profile/public_history_card.dart';
import 'package:petal/widgets/profile/profile_follow_button.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class PublicProfilePage extends StatefulWidget {
  final String profileId;
  const PublicProfilePage({super.key, required this.profileId});
  @override
  State<PublicProfilePage> createState() => _PublicProfilePageState();
}

class _PublicProfilePageState extends State<PublicProfilePage> {
  SocialProfile? _profile;
  List<WatchHistoryItem> _history = const [];
  bool _loading = true;
  String? _viewer;
  String? _error;
  String? _historyError;
  MediaType? _filter;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _viewer = BackendApi.profileCacheKey;
    BackendApi.authState.addListener(_onViewerChanged);
    _load();
  }

  @override
  void dispose() {
    BackendApi.authState.removeListener(_onViewerChanged);
    super.dispose();
  }

  void _onViewerChanged() {
    final viewer = BackendApi.profileCacheKey;
    if (viewer == _viewer) return;
    setState(() {
      _viewer = viewer;
      _profile = null;
      _loading = true;
    });
    _load();
  }

  @override
  void didUpdateWidget(covariant PublicProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profileId != widget.profileId) {
      _profile = null;
      _history = const [];
      _loading = true;
      _filter = null;
      _load();
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final id = widget.profileId;
    try {
      final profile = await SocialApi.profile(id);
      if (!mounted || generation != _generation) return;
      if (profile == null) throw StateError('Profile unavailable');
      setState(() {
        _profile = profile;
        _error = null;
      });
      try {
        final response = await BackendApi.dio.get(
          '${Api.ServerUrl}/track/states/$id',
        );
        final rows = response.data['result'] as List? ?? const [];
        final history = groupWatchHistory(
          rows
              .map(
                (e) => WatchHistoryItem.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList(),
        );
        if (!mounted || generation != _generation) return;
        setState(() {
          _history = history;
          _historyError = null;
          _loading = false;
        });
      } catch (_) {
        if (mounted && generation == _generation)
          setState(() {
            _historyError = 'Watch history is unavailable.';
            _loading = false;
          });
      }
    } catch (_) {
      if (mounted && generation == _generation)
        setState(() {
          _error = 'Could not load profile.';
          _loading = false;
        });
    }
  }

  Widget _stat(int value, String label) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        '$value',
        style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
      ),
      Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.mutedForeground,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final compact = TvLayout.isCompact(context);
    final colors = Theme.of(context).colorScheme;
    final me = BackendApi.authState.selectedProfile?.id;
    final profile = _profile;
    final plays = historyTimeline(_history);
    final movies = plays
        .where((p) => p.item.mediaType == MediaType.movie)
        .length;
    final episodes = plays
        .where((p) => p.item.mediaType == MediaType.show)
        .length;
    final shows = plays
        .where((p) => p.item.mediaType == MediaType.show)
        .map((p) => p.item.tmdbId)
        .toSet()
        .length;
    final filtered = plays
        .where((p) => _filter == null || p.item.mediaType == _filter)
        .toList();
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(height: MediaQuery.viewPaddingOf(context).top),
        ),
        if (profile == null)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: _loading
                  ? const PetalActivityIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 12,
                      children: [
                        Text(_error ?? 'Profile unavailable'),
                        PetalButton.secondary(
                          onPressed: () {
                            setState(() => _loading = true);
                            _load();
                          },
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
            ),
          )
        else ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Flex(
                direction: compact ? Axis.vertical : Axis.horizontal,
                mainAxisSize: MainAxisSize.min,
                spacing: compact ? 12 : 28,
                children: [
                  SocialAvatar(
                    name: profile.name,
                    avatar: profile.avatar,
                    size: compact ? 88 : 128,
                  ),
                  Flexible(
                    fit: FlexFit.loose,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: compact
                          ? CrossAxisAlignment.center
                          : CrossAxisAlignment.start,
                      spacing: 10,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            profile.name,
                            textAlign: compact
                                ? TextAlign.center
                                : TextAlign.start,
                            style: TextStyle(
                              fontSize: compact ? 26 : 40,
                              letterSpacing: -.6,
                              fontWeight: FontWeight.w700,
                              height: 1.1,
                            ),
                          ),
                        ),
                        if (me == profile.id)
                          Text(
                            'Your profile',
                            style: TextStyle(
                              fontSize: 15,
                              color: colors.mutedForeground,
                            ),
                          )
                        else if (me != null)
                          ProfileFollowButton(profile: profile),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(child: CurrentlyWatching(profileId: profile.id)),
          if (_loading)
            const SliverToBoxAdapter(
              child: Center(child: PetalActivityIndicator()),
            )
          else if (_historyError != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  spacing: 10,
                  children: [
                    Text(_historyError!),
                    PetalButton.secondary(
                      onPressed: _load,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: PetalCard(
                  child: Row(
                    children: [
                      Expanded(child: _stat(movies, 'Movie plays')),
                      Expanded(child: _stat(shows, 'TV shows')),
                      Expanded(child: _stat(episodes, 'Episode plays')),
                    ],
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
                child: Text(
                  'Watch history',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if (plays.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                  child: PetalFilters<MediaType?>(
                    options: const {
                      null: 'All',
                      MediaType.movie: 'Movies',
                      MediaType.show: 'TV Shows',
                    },
                    value: _filter,
                    onChanged: (type) => setState(() => _filter = type),
                  ),
                ),
              ),
            if (filtered.isEmpty)
              SliverToBoxAdapter(
                child: PetalStatus(
                  icon: LucideIcons.history,
                  title: plays.isEmpty
                      ? 'No public watch history'
                      : 'No ${_filter == MediaType.movie ? 'movies' : 'TV shows'} here',
                  action: plays.isEmpty
                      ? null
                      : PetalButton.secondary(
                          onPressed: () => setState(() => _filter = null),
                          child: const Text('Show all'),
                        ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverGrid.builder(
                  gridDelegate: PosterGridDelegate(context, captions: true),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) => PublicHistoryCard(
                    key: ValueKey(filtered[i].key),
                    play: filtered[i],
                  ),
                ),
              ),
          ],
        ],
        SliverToBoxAdapter(
          child: SizedBox(
            height: 16 + (compact ? DockClearance.of(context) : 16),
          ),
        ),
      ],
    );
  }
}
