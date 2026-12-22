import 'package:flutter/cupertino.dart' as ios;
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/api/upcoming_releases.dart';
import 'package:petal/models/upcoming_item.dart';
import 'package:petal/widgets/home/release_tile.dart';
import 'package:petal/widgets/home_section.dart';
import 'package:petal/widgets/library/library_panel.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class ReleaseCalendar extends StatefulWidget {
  const ReleaseCalendar({super.key});

  @override
  State<ReleaseCalendar> createState() => _ReleaseCalendarState();
}

class _ReleaseCalendarState extends State<ReleaseCalendar> {
  late DateTime _selected = _date(DateTime.now());
  late DateTime _month = DateTime(_selected.year, _selected.month);

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  bool _loading = true;
  bool _failed = false;

  Future<void> _refresh() async {
    try {
      await UpcomingReleases.fetch();
      _failed = false;
    } catch (_) {
      _failed = true;
    }
    if (mounted) setState(() => _loading = false);
  }

  static DateTime _date(DateTime day) => DateTime(day.year, day.month, day.day);

  void _select(DateTime day) => setState(() {
    _selected = day;
    _month = DateTime(day.year, day.month);
  });

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: UpcomingReleases.items,
    builder: (context, items, _) {
      final byDay = <DateTime, List<UpcomingItem>>{};
      for (final item in items) {
        byDay.putIfAbsent(_date(item.airDate), () => []).add(item);
      }
      final today = _date(DateTime.now());
      final dates = byDay.keys.toList()..sort();
      final next = dates.where((date) => date.isAfter(_selected)).firstOrNull;
      final dayItems = byDay[_selected] ?? const <UpcomingItem>[];
      return HomeSection(
        title: 'Release calendar',
        editorial: true,
        trailing: PetalButton.ghost(
          onPressed: _selected == today ? null : () => _select(today),
          child: const Text('Today'),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final month = _monthPanel(context, byDay, today);
              final agenda = dayItems.isEmpty
                  ? _emptyDay(context, next, today)
                  : _agenda(dayItems);
              if (constraints.maxWidth < 630) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [month, agenda],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  SizedBox(width: 320, child: month),
                  Expanded(child: agenda),
                ],
              );
            },
          ),
        ),
      );
    },
  );

  Widget _monthPanel(
    BuildContext context,
    Map<DateTime, List<UpcomingItem>> byDay,
    DateTime today,
  ) {
    final colors = Theme.of(context).colorScheme;
    final lead = _month.weekday % 7;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final rows = (lead + days + 6) ~/ 7;
    final limit = UpcomingReleases.lastDay(today);
    final canGoBack = _month.isAfter(today);
    final canGoForward = _month.isBefore(DateTime(limit.year, limit.month));
    void move(int delta) {
      final start = DateTime(_month.year, _month.month + delta);
      final releases =
          byDay.keys
              .where(
                (day) =>
                    day.year == start.year &&
                    day.month == start.month &&
                    !day.isBefore(today),
              )
              .toList()
            ..sort();
      _select(releases.firstOrNull ?? (start.isBefore(today) ? today : start));
    }

    return GestureDetector(
      onHorizontalDragEnd: (details) {
        final speed = details.primaryVelocity ?? 0;
        if (speed > 120 && canGoBack) move(-1);
        if (speed < -120 && canGoForward) move(1);
      },
      child: LibraryPanel(
        padding: const EdgeInsets.all(12),
        child: Column(
          spacing: 4,
          children: [
            Row(
              children: [
                PetalIconButton(
                  icon: const Icon(
                    LucideIcons.chevronLeft,
                    semanticLabel: 'Previous month',
                  ),
                  onPressed: canGoBack ? () => move(-1) : null,
                ),
                Expanded(
                  child: Text(
                    '${_months[_month.month - 1]} ${_month.year}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ),
                PetalIconButton(
                  icon: const Icon(
                    LucideIcons.chevronRight,
                    semanticLabel: 'Next month',
                  ),
                  onPressed: canGoForward ? () => move(1) : null,
                ),
              ],
            ),
            Row(
              children: [
                for (final label in const [
                  'Su',
                  'Mo',
                  'Tu',
                  'We',
                  'Th',
                  'Fr',
                  'Sa',
                ])
                  Expanded(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.mutedForeground,
                      ),
                    ),
                  ),
              ],
            ),
            for (var row = 0; row < rows; row++)
              Row(
                spacing: 2,
                children: [
                  for (var col = 0; col < 7; col++)
                    Expanded(
                      child: _dayButton(
                        context,
                        row * 7 + col - lead + 1,
                        days,
                        byDay,
                        today,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _dayButton(
    BuildContext context,
    int number,
    int days,
    Map<DateTime, List<UpcomingItem>> byDay,
    DateTime today,
  ) {
    if (number < 1 || number > days) return const SizedBox(height: 38);
    final day = DateTime(_month.year, _month.month, number);
    final count = byDay[day]?.length ?? 0;
    final selected = day == _selected;
    final available =
        count > 0 ||
        (!day.isBefore(today) && !day.isAfter(UpcomingReleases.lastDay(today)));
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label:
          '${_months[day.month - 1]} $number, $count ${count == 1 ? 'release' : 'releases'}',
      selected: selected,
      child: ios.CupertinoButton(
        padding: EdgeInsets.zero,
        color: selected
            ? colors.primary
            : day == today
            ? colors.primary.withValues(alpha: .16)
            : null,
        onPressed: available ? () => _select(day) : null,
        child: SizedBox(
          height: 38,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 3,
            children: [
              Flexible(
                child: ExcludeSemantics(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$number',
                      style: TextStyle(
                        fontSize: 15,
                        color: selected
                            ? colors.primaryForeground
                            : !available
                            ? colors.mutedForeground
                            : colors.foreground,
                        fontWeight: selected || count > 0
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 4,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 2,
                  children: [
                    for (var i = 0; i < count && i < 3; i++)
                      SizedBox.square(
                        dimension: 4,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: selected
                                ? colors.primaryForeground
                                : colors.primary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyDay(BuildContext context, DateTime? next, DateTime today) {
    final colors = Theme.of(context).colorScheme;
    final empty = UpcomingReleases.items.value.isEmpty;
    final label = _selected == today
        ? 'today'
        : 'on ${_months[_selected.month - 1]} ${_selected.day}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(
          empty && _loading
              ? 'Checking releases…'
              : empty && _failed
              ? 'Couldn’t load releases.'
              : empty
              ? 'No releases in the next ${UpcomingReleases.daysAhead} days. Add titles to your watchlist to follow their release dates.'
              : 'No releases $label.',
          style: TextStyle(fontSize: 15, color: colors.mutedForeground),
        ),
        if (next != null)
          PetalButton.ghost(
            leading: const Icon(LucideIcons.calendarDays, size: 18),
            onPressed: () => _select(next),
            child: Text(
              'Next release · ${_months[next.month - 1]} ${next.day}',
            ),
          )
        else if (empty && _failed && !_loading)
          PetalButton.ghost(
            onPressed: () {
              setState(() => _loading = true);
              _refresh();
            },
            child: const Text('Retry'),
          ),
      ],
    );
  }

  Widget _agenda(List<UpcomingItem> items) => LibraryPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Text(
              '${_months[_selected.month - 1]} ${_selected.day}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            PetalCountBadge(
              child: Text(
                '${items.length} ${items.length == 1 ? 'release' : 'releases'}',
              ),
            ),
          ],
        ),
        for (final item in items) ReleaseTile(item: item),
      ],
    ),
  );

  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
}
