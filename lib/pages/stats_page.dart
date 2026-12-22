import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/models/watch_history/day_watch.dart';
import 'package:petal/models/watch_history/watch_stats_snapshot.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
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
  late DateTime _month;
  DateTime? _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _selectedDay = DateTime(now.year, now.month, now.day);
    BackendCache.fetchWatchHistory();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ValueListenableBuilder(
        valueListenable: BackendCache.watchHistory,
        builder: (context, history, _) {
          final stats = WatchStatsSnapshot.fromHistory(history, month: _month);
          final selected =
              _selectedDay ?? DateTime(_month.year, _month.month, 1);
          final dayItems =
              stats.titlesByDay[DateTime(
                selected.year,
                selected.month,
                selected.day,
              )] ??
              const <DayWatch>[];
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final month = WatchCalendar.monthName(_month.month);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Row(
                    spacing: 10,
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: const Text(
                            'Stats',
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      if (selected != today)
                        PetalButton.secondary(
                          onPressed: () => setState(() {
                            _month = DateTime(today.year, today.month);
                            _selectedDay = today;
                          }),
                          child: const Text('Today'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  PetalCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _totals(
                          'All time',
                          stats.shows,
                          stats.movies,
                          stats.episodes,
                        ),
                        const SizedBox(height: 12),
                        Divider(),
                        const SizedBox(height: 12),
                        _totals(
                          '$month ${_month.year}',
                          stats.showsThisMonth,
                          stats.moviesThisMonth,
                          stats.episodesThisMonth,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Wrap(
                      spacing: 20,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        _metric(
                          LucideIcons.play,
                          '${stats.plays} ${stats.plays == 1 ? 'play' : 'plays'}',
                        ),
                        _metric(
                          LucideIcons.flame,
                          '${stats.streak}-day streak',
                        ),
                      ],
                    ),
                  ),
                  WatchCalendar(
                    stats: stats,
                    selectedDay: _selectedDay,
                    onMonthChanged: (value) => setState(() {
                      _month = value;
                      _selectedDay =
                          value.year == now.year && value.month == now.month
                          ? today
                          : DateTime(value.year, value.month, 1);
                    }),
                    onDaySelected: (value) =>
                        setState(() => _selectedDay = value),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    historyDayLabel(context, selected),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (dayItems.isEmpty)
                    Text(
                      'No plays on this day.',
                      style: TextStyle(
                        fontSize: 15,
                        color: Theme.of(context).colorScheme.mutedForeground,
                      ),
                    )
                  else
                    for (final item in dayItems) DayWatchTile(item: item),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _metric(IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 16),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    ],
  );

  Widget _totals(String label, int shows, int movies, int episodes) => Column(
    children: [
      Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (value, name) in [
            (shows, 'Shows'),
            (movies, 'Movies'),
            (episodes, 'Episodes'),
          ])
            Expanded(
              child: Semantics(
                label: '$label, $value $name',
                excludeSemantics: true,
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$value',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ],
  );
}
