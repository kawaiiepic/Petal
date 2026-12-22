import 'package:go_router/go_router.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/models/watch_history/day_watch.dart';
import 'package:petal/models/watch_history/watch_stats_snapshot.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/ios/petal_status.dart';
import 'package:petal/widgets/library/history_dates.dart';
import 'package:petal/widgets/stats/day_watch_tile.dart';
import 'package:petal/widgets/watch_calendar.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  DateTime? _month;
  DateTime? _selectedDay;
  late Future<void> _load = BackendCache.fetchWatchHistory();
  final _dayHeading = GlobalKey();
  int _visiblePlays = 10;

  void _selectDay(DateTime value) {
    setState(() {
      _selectedDay = value;
      _visiblePlays = 10;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final heading = _dayHeading.currentContext;
      if (heading == null) return;
      Scrollable.ensureVisible(
        heading,
        alignment: .55,
        duration: MediaQuery.disableAnimationsOf(heading)
            ? Duration.zero
            : const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: FutureBuilder<void>(
          future: _load,
          builder: (context, request) => ValueListenableBuilder(
            valueListenable: BackendCache.watchHistory,
            builder: (context, history, _) {
              final stats = WatchStatsSnapshot.fromHistory(
                history,
                month: _month,
              );
              if (stats.plays == 0) {
                if (request.connectionState != ConnectionState.done) {
                  return const Center(child: PetalActivityIndicator());
                }
                return SingleChildScrollView(
                  child: request.hasError
                      ? PetalStatus(
                          icon: LucideIcons.wifiOff,
                          title: 'Couldn’t load your stats',
                          message: 'Check your connection and try again.',
                          action: PetalButton.primary(
                            onPressed: () => setState(
                              () => _load = BackendCache.fetchWatchHistory(
                                force: true,
                              ),
                            ),
                            child: const Text('Retry'),
                          ),
                        )
                      : PetalStatus(
                          icon: LucideIcons.calendarDays,
                          title: 'Your viewing stats',
                          message: 'Finish a movie or episode to see your viewing calendar and start a streak.',
                          action: PetalButton.primary(
                            leading: const Icon(LucideIcons.search, size: 18),
                            onPressed: () => context.go('/search'),
                            child: const Text('Find something to watch'),
                          ),
                        ),
                );
              }
              return Align(
                alignment: Alignment.topCenter,
                child: _content(context, stats),
              );
            },
          ),
        ),
      ),
    ),
  );

  Widget _content(BuildContext context, WatchStatsSnapshot stats) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final month = stats.month;
    final days = stats.activityByDay.keys.where(
      (d) =>
          d.year == month.year && d.month == month.month && !d.isAfter(today),
    );
    final selected =
        _selectedDay ??
        (days.isEmpty
            ? (month == DateTime(now.year, now.month) ? today : month)
            : days.reduce((a, b) => a.isAfter(b) ? a : b));
    final items = stats.titlesByDay[selected] ?? const <DayWatch>[];
    final colors = Theme.of(context).colorScheme;
    final calendar = WatchCalendar(
      stats: stats,
      selectedDay: selected,
      onMonthChanged: (value) => setState(() {
        _visiblePlays = 10;
        _month = value;
        _selectedDay = null;
      }),
      onDaySelected: _selectDay,
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          key: _dayHeading,
          header: true,
          liveRegion: true,
          child: Text(
            historyDayLabel(context, selected),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 10),
        if (items.isEmpty)
          Text(
            'No plays on this day.',
            style: TextStyle(fontSize: 15, color: colors.mutedForeground),
          )
        else
          for (final item in items.take(_visiblePlays))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DayWatchTile(item: item),
            ),
        if (items.length > _visiblePlays)
          PetalButton.secondary(
            onPressed: () => setState(() => _visiblePlays += 10),
            child: const Text('Show more plays'),
          ),
      ],
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.sizeOf(context).width >= 740 ? 24 : 8,
        16,
        32,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: const Text(
                    'Stats',
                    style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              if (selected != today)
                PetalButton.secondary(
                  onPressed: () => setState(() {
                    _visiblePlays = 10;
                    _month = null;
                    _selectedDay = today;
                  }),
                  child: const Text('Today'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              _metric(
                LucideIcons.play,
                '${stats.plays} total ${stats.plays == 1 ? 'play' : 'plays'}',
              ),
              if (stats.streak > 0)
                _metric(LucideIcons.flame, '${stats.streak}-day streak'),
            ],
          ),
          const SizedBox(height: 16),
          _Totals(stats: stats),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, box) => box.maxWidth >= 740
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 24,
                    children: [
                      Expanded(child: calendar),
                      Expanded(child: details),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 20,
                    children: [calendar, details],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _metric(IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
      Flexible(
        child: Text(
          label,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        ),
      ),
    ],
  );
}

class _Totals extends StatelessWidget {
  const _Totals({required this.stats});
  final WatchStatsSnapshot stats;
  @override
  Widget build(BuildContext context) {
    final month = WatchCalendar.monthName(stats.month.month);
    final colors = Theme.of(context).colorScheme;
    final small = TextStyle(fontSize: 14, color: colors.mutedForeground);
    return PetalCard(
      child: Column(
        spacing: 8,
        children: [
          for (final (period, shows, movies, episodes) in [
            ('All time', stats.shows, stats.movies, stats.episodes),
            (
              '${month.substring(0, 3)} ${stats.month.year}',
              stats.showsThisMonth,
              stats.moviesThisMonth,
              stats.episodesThisMonth,
            ),
          ]) ...[
            if (period != 'All time') Divider(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 4,
                  child: Text(
                    period,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                for (final (value, name) in [
                  (shows, 'Shows'),
                  (movies, 'Movies'),
                  (episodes, 'Episodes'),
                ])
                  Expanded(
                    flex: 3,
                    child: Semantics(
                      label: '$period, $value $name',
                      excludeSemantics: true,
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '$value',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: period == 'All time'
                                    ? colors.foreground
                                    : colors.primary,
                              ),
                            ),
                          ),
                          if (period == 'All time')
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(name, style: small),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
