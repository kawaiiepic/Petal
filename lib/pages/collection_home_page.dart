import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/ios/petal_status.dart';
import 'package:petal/widgets/media/poster_card_shelf.dart';
import 'dart:math' as math;
import 'package:go_router/go_router.dart';
import 'package:petal/models/library/collection_section.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:petal/widgets/ios/petal_filters.dart';
import 'package:petal/models/media_type.dart';
import 'dart:async';

import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/api/collection_history.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/models/library/collection_history_entry.dart';
import 'package:petal/models/library/library_title.dart';
import 'package:petal/utils/collection_progress.dart';
import 'package:petal/widgets/collection/collection_card.dart';
import 'package:petal/widgets/collection/empty_collection_row.dart';
import 'package:petal/widgets/collection/library_poster_card.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:petal/widgets/media/media_shelf.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class CollectionHomePage extends StatefulWidget {
  final CollectionSection? section;
  const CollectionHomePage({super.key, this.section});

  @override
  State<CollectionHomePage> createState() => _CollectionHomePageState();
}

class _CollectionHomePageState extends State<CollectionHomePage> {
  List<CollectionHistoryEntry> _entries = [];
  int _generation = 0;
  bool _loading = true;
  MediaType? _mediaFilter;
  final _scroll = ScrollController();

  // Keep titles reachable when a lookup returns no episode total without guessing they finished.
  bool _inProgress(CollectionHistoryEntry entry) =>
      isWatching(entry.item, tmdbEpisodeCount: entry.episodeCount) ||
      ((entry.metadataUnavailable || entry.metadata != null) &&
          entry.episodeCount == null &&
          entry.item.mediaType == MediaType.show && !isPlanned(entry.item));

  bool _matches(MediaType type) => _mediaFilter == null || _mediaFilter == type;

  void _setFilter(MediaType? type) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() => _mediaFilter = type);
  }

  Widget _filters(BuildContext context) {
    return PetalFilters<MediaType?>(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      options: const {null: 'All', MediaType.show: 'TV Shows', MediaType.movie: 'Movies'},
      value: _mediaFilter,
      keyFor: (type) => ValueKey('collection-filter:${type?.name ?? 'all'}'),
      onChanged: _setFilter,
    );
  }

  @override
  void initState() {
    super.initState();
    _reloadHistory();
    BackendCache.watchHistory.addListener(_reloadHistory);
  }

  void _reloadHistory() {
    final generation = ++_generation;
    unawaited(
      loadCollectionHistory(
        BackendCache.watchHistory.value,
        isCurrent: () => mounted && generation == _generation,
        onUpdate: (entries) {
          if (!mounted || generation != _generation) return;
          setState(() {
            _entries = entries;
            _loading = false;
          });
        },
      ),
    );
  }

  @override
  void dispose() {
    _generation++;
    _scroll.dispose();
    BackendCache.watchHistory.removeListener(_reloadHistory);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([UserLibrary.watchlist, UserLibrary.ratings]),
    builder: (context, _) {
      final watchlist = UserLibrary.watchlistTitles().where((title) => _matches(title.type)).toList();
      final liked = UserLibrary.ratedTitles().where((title) => _matches(title.type)).toList();
      final entries = _entries.where((e) => _matches(e.item.mediaType));
      final watching = entries.where(_inProgress).toList();
      final watched = entries.where((e) =>
        isFinished(e.item, tmdbEpisodeCount: e.episodeCount)).toList();
      final planned = entries.where((e) => isPlanned(e.item)).toList();
      final section = widget.section;
      Widget scrollContent;
      if (section != null) {
        final content = switch (section) {
          CollectionSection.watching => _historyShelf(section, watching),
          CollectionSection.watchlist => _libraryShelf(section, watchlist),
          CollectionSection.liked => _libraryShelf(section, liked),
          CollectionSection.watched => _historyShelf(section, watched),
          CollectionSection.planned => _historyShelf(section, planned),
        };
        scrollContent = ListView(
          controller: _scroll, primary: false,
          key: PageStorageKey('collection:${section.name}'),
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 32),
          children: [content],
        );
      } else {
      scrollContent = ListView(
        controller: _scroll, primary: false,
        key: const PageStorageKey('collection:all'),
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _historyShelf(CollectionSection.watching, watching),
          _libraryShelf(CollectionSection.watchlist, watchlist),
          _libraryShelf(CollectionSection.liked, liked),
          _historyShelf(CollectionSection.watched, watched),
          _historyShelf(CollectionSection.planned, planned),
        ],
      );
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _filters(context),
        Expanded(child: scrollContent),
      ]);
    },
  );

  bool _hasTitles(CollectionSection section) => switch (section) {
    CollectionSection.watching => _entries.any(_inProgress),
    CollectionSection.watched => _entries.any((e) =>
        isFinished(e.item, tmdbEpisodeCount: e.episodeCount)),
    CollectionSection.planned => _entries.any((e) => isPlanned(e.item)),
    CollectionSection.watchlist => UserLibrary.watchlistTitles().isNotEmpty,
    CollectionSection.liked => UserLibrary.ratedTitles().isNotEmpty,
  };

  Widget _emptySection(CollectionSection section) {
    if (_mediaFilter != null && _hasTitles(section)) {
      final shows = _mediaFilter == MediaType.show;
      return PetalStatus(
        icon: shows ? LucideIcons.tv : LucideIcons.clapperboard,
        title: shows ? 'No TV shows here' : 'No movies here',
        action: PetalButton.primary(
          onPressed: () => _setFilter(null),
          child: const Text('Show all titles'),
        ),
      );
    }
    final (icon, title, hint) = switch (section) {
      CollectionSection.watching => (
        LucideIcons.play, 'Nothing in progress',
        'Start a movie or episode and you can resume it here.',
      ),
      CollectionSection.watchlist => (
        LucideIcons.bookmark, 'Save something for later',
        'Tap the bookmark on a movie or show to add it here.',
      ),
      CollectionSection.liked => (
        LucideIcons.heart, 'No favorites yet',
        'Like or love a title to keep it here and personalize your matches.',
      ),
      CollectionSection.watched => (
        LucideIcons.circleCheck, 'Nothing finished yet',
        'Finish a movie or the last episode of a show to see it here.',
      ),
      CollectionSection.planned => (
        LucideIcons.listVideo, 'No unstarted titles',
        'To save a movie or show for later, add it to your watchlist.',
      ),
    };
    final openList = (section == CollectionSection.watching ||
        section == CollectionSection.planned) && UserLibrary.watchlistTitles().isNotEmpty;
    return PetalStatus(
      icon: icon,
      title: title,
      message: hint,
      action: PetalButton.primary(
        leading: Icon(openList ? LucideIcons.bookmark : LucideIcons.search, size: 18),
        onPressed: () {
          if (openList) {
            context.push(CollectionSection.watchlist.route);
          } else {
            context.go('/search');
          }
        },
        child: Text(openList ? 'Open watchlist' : 'Find a title'),
      ),
    );
  }

  Widget _shelf(
    CollectionSection section,
    int? count, {
    required int itemCount,
    required IndexedWidgetBuilder itemBuilder,
    bool landscape = false,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.section == null) Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 20, 0),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Semantics(
            button: true,
            child: FocusableActionDetector(
              mouseCursor: SystemMouseCursors.click,
              shortcuts: const {
                SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
                SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
              },
              actions: {
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    context.push(section.route);
                    return null;
                  },
                ),
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => context.push(section.route),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            section.label,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.foreground,
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      if (count != null) PetalCountBadge(child: Text('$count')),
                      Icon(LucideIcons.chevronRight, size: 16,
                        color: Theme.of(context).colorScheme.mutedForeground),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      if (itemCount == 0 && widget.section != null)
        _emptySection(section)
      else if (itemCount == 0)
        EmptyCollectionRow(text: _mediaFilter != null
          ? 'No ${_mediaFilter == MediaType.show ? 'shows' : 'movies'} here. Select All to see both.'
          : switch (section) {
              CollectionSection.watching => 'Start watching to pick up where you left off.',
              CollectionSection.watchlist => 'Tap the bookmark on a title to save it here.',
              CollectionSection.liked => 'Titles you like or love will appear here.',
              CollectionSection.watched => 'Finished movies and shows will appear here.',
              CollectionSection.planned => 'No unstarted titles in your history.',
            })
      else
        LayoutBuilder(
          builder: (context, constraints) {
            // Size the slot from the artwork width plus its two caption lines.
            // Do not calculate landscape width from the caption-inclusive height.
            if (!landscape) {
              const padding = EdgeInsets.symmetric(horizontal: 20);
              if (widget.section != null) {
                return GridView.builder(primary: false, shrinkWrap: true, padding: padding,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: PosterGridDelegate(context, captions: true),
                    itemCount: itemCount, itemBuilder: itemBuilder);
              }
              return PosterCardShelf(captions: true, padding: padding,
                  itemCount: math.min(itemCount, 6), itemBuilder: itemBuilder);
            }
            final available = (constraints.maxWidth - 40).clamp(1.0, 240.0).toDouble();
            final width = available;
            final artworkHeight = width * 9 / 16;
            final captionHeight = MediaQuery.textScalerOf(context).scale(32) + 6;
            if (widget.section != null) {
              final gap = 12.0;
              final contentWidth = math.max(1.0, constraints.maxWidth - 40);
              const targetWidth = 220.0;
              final columns = math.max(1, ((contentWidth + gap) / (targetWidth + gap)).floor());
              final cellWidth = (contentWidth - gap * (columns - 1)) / columns;
              final cellHeight = cellWidth * 9 / 16 + captionHeight;
              return GridView.builder(
                primary: false, shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns, mainAxisExtent: cellHeight,
                  crossAxisSpacing: gap, mainAxisSpacing: gap),
                itemCount: itemCount, itemBuilder: itemBuilder,
              );
            }
            return MediaShelf(
              orientation: Orientation.landscape,
              cardHeight: artworkHeight + captionHeight,
              cardWidth: width,
              spacing: 8,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: math.min(itemCount, 6),
              itemBuilder: itemBuilder,
            );
          },
        ),
      const SizedBox(height: 2),
    ],
  );

  Widget _libraryShelf(CollectionSection title, List<LibraryTitle> titles) => _shelf(
    title,
    titles.length,
    itemCount: titles.length,
    itemBuilder: (_, index) {
      final item = titles[index];
      return LibraryPosterCard(
        key: ValueKey((item.type, item.tmdbId)),
        title: item,
      );
    },
  );

  Widget _historyShelf(CollectionSection title, List<CollectionHistoryEntry> entries) =>
      _shelf(
        title,
        _loading ? null : entries.length,
        itemCount: _loading ? 5 : entries.length,
        landscape: true,
        itemBuilder: (context, index) {
          if (_loading) {
            return const Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: MediaCard(
                  orientation: Orientation.landscape,
                  isLoading: true,
                )),
                SizedBox(height: 38),
              ],
            );
          }
          final entry = entries[index];
          final item = entry.item;
          return CollectionCard(
            key: ValueKey('collection-${item.mediaType.name}-${item.tmdbId}'),
            entry: entry,
          );
        },
      );
}
