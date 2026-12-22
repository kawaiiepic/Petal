import 'package:petal/widgets/ios/petal_filters.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/api/history_actions.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/utils/history_timeline.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/ios/petal_status.dart';
import 'package:petal/widgets/library/history_dates.dart';
import 'package:petal/widgets/library/history_play_card.dart';
import 'package:petal/widgets/library/library_page_frame.dart';
import 'package:petal/widgets/library/library_page_header.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class WatchHistoryPage extends StatefulWidget {
  const WatchHistoryPage({super.key});

  @override
  State<WatchHistoryPage> createState() => _WatchHistoryPageState();
}

class _WatchHistoryPageState extends State<WatchHistoryPage> {
  bool _busy = false;
  String? _error;
  MediaType? _filter;
  static const _filters = <MediaType?, String>{
    null: 'All',
    MediaType.show: 'TV Shows',
    MediaType.movie: 'Movies',
  };

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() =>
      _run(() => BackendCache.fetchWatchHistory(force: true));

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = HistoryActions.errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => LibraryPageFrame(
    header: LibraryPageHeader(
      title: TvLayout.isCompact(context) ? 'History' : 'Playback history',
      description: 'Browse past plays and edit your watch progress.',
      icon: LucideIcons.history,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: PetalFilters<MediaType?>(
                  options: _filters,
                  value: _filter,
                  onChanged: (filter) => setState(() => _filter = filter),
                ),
              ),
              if (MediaQuery.sizeOf(context).width >= 520)
                PetalButton.secondary(
                  leading: const Icon(LucideIcons.refreshCw, size: 16),
                  onPressed: _busy ? null : _refresh,
                  child: const Text('Refresh'),
                )
              else
                PetalIconButton(
                  icon: const Icon(
                    LucideIcons.refreshCw,
                    size: 19,
                    semanticLabel: 'Refresh history',
                  ),
                  onPressed: _busy ? null : _refresh,
                ),
            ],
          ),
        ),
        ValueListenableBuilder(
          valueListenable: HistoryActions.canUndo,
          builder: (context, canUndo, _) => !canUndo
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: PetalButton.ghost(
                      leading: const Icon(LucideIcons.undo2, size: 16),
                      onPressed: _busy ? null : () => _run(HistoryActions.undo),
                      child: const Text('Undo last edit'),
                    ),
                  ),
                ),
        ),
        if (_busy) const LinearProgressIndicator(),
        Expanded(
          child: ValueListenableBuilder(
            valueListenable: BackendCache.watchHistory,
            builder: (context, items, _) {
              final days = historyByDay(items, filter: _filter);
              if (days.isEmpty) {
                return _busy
                    ? const SizedBox.shrink()
                    : ListView(children: [_empty()]);
              }
              return LayoutBuilder(
                builder: (context, constraints) {
                  final columns = ((constraints.maxWidth - 28) / 380)
                      .floor()
                      .clamp(1, 3);
                  // Keep a single lazy list. A separate sliver for each day
                  // would start fetching artwork for every day at once.
                  final rows = [
                    for (final day in days.entries)
                      for (var i = 0; i < day.value.length; i += columns)
                        (day: day.key, groups: day.value, start: i),
                  ];
                  return ListView.builder(
                    key: ValueKey(_filter),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 48),
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (index == 0 && _error != null) Text(_error!),
                          if (row.start == 0)
                            Padding(
                              padding: const EdgeInsets.only(
                                top: 18,
                                bottom: 10,
                              ),
                              child: Semantics(
                                header: true,
                                child: Text(
                                  historyDayLabel(context, row.day),
                                  style: const TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 12,
                            children: [
                              for (
                                var i = row.start;
                                i < row.start + columns;
                                i++
                              )
                                Expanded(
                                  child: i >= row.groups.length
                                      ? const SizedBox.shrink()
                                      : HistoryPlayCard(
                                          key: ValueKey(
                                            row.groups[i].first.key,
                                          ),
                                          plays: row.groups[i],
                                        ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );

  Widget _empty() {
    if (_error case final error?) {
      return PetalStatus(
        icon: LucideIcons.wifiOff,
        title: 'Couldn’t load history',
        message: error,
        action: PetalButton.primary(
          onPressed: _refresh,
          child: const Text('Try again'),
        ),
      );
    }
    if (_filter != null) {
      return PetalStatus(
        icon: LucideIcons.history,
        title: _filter == MediaType.movie ? 'No movies yet' : 'No TV shows yet',
        action: PetalButton.primary(
          onPressed: () => setState(() => _filter = null),
          child: const Text('Show all'),
        ),
      );
    }
    return PetalStatus(
      icon: LucideIcons.history,
      title: 'No playback history yet',
      message: 'Finished movies and episodes will appear here.',
      action: PetalButton.primary(
        onPressed: () => context.go('/search'),
        child: const Text('Find something to watch'),
      ),
    );
  }
}
