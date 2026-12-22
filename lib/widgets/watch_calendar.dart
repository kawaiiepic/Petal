import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/models/watch_history/watch_stats_snapshot.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class WatchCalendar extends StatelessWidget {
  final WatchStatsSnapshot stats;
  final DateTime? selectedDay;
  final ValueChanged<DateTime>? onMonthChanged;
  final ValueChanged<DateTime>? onDaySelected;

  const WatchCalendar({
    super.key,
    required this.stats,
    this.selectedDay,
    this.onMonthChanged,
    this.onDaySelected,
  });

  @override
  Widget build(BuildContext context) {
    final month = stats.month;
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final lead = first.weekday % 7;
    final cells = lead + daysInMonth;
    final rows = ((cells + 6) / 7).floor();
    const labels = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final canAdvance = month.isBefore(DateTime(now.year, now.month));
    final max = stats.activityByDay.entries
        .where((e) => e.key.year == month.year && e.key.month == month.month)
        .map((e) => e.value)
        .fold<int>(1, (a, b) => a > b ? a : b);

    return GestureDetector(
      onHorizontalDragEnd: onMonthChanged == null
          ? null
          : (details) {
              final velocity = details.primaryVelocity ?? 0;
              if (velocity > 120)
                onMonthChanged!(DateTime(month.year, month.month - 1));
              if (velocity < -120 && canAdvance)
                onMonthChanged!(DateTime(month.year, month.month + 1));
            },
      child: glass.GlassContainer(
        useOwnLayer: true,
        shape: const glass.LiquidRoundedSuperellipse(borderRadius: 16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  PetalButton.ghost(
                    child: const Icon(
                      LucideIcons.chevronLeft,
                      semanticLabel: 'Previous month',
                    ),
                    onPressed: onMonthChanged == null
                        ? null
                        : () => onMonthChanged!(
                            DateTime(month.year, month.month - 1),
                          ),
                  ),
                  Expanded(
                    child: Text(
                      '${monthName(month.month)} ${month.year}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  PetalButton.ghost(
                    child: const Icon(
                      LucideIcons.chevronRight,
                      semanticLabel: 'Next month',
                    ),
                    onPressed: onMonthChanged == null || !canAdvance
                        ? null
                        : () => onMonthChanged!(
                            DateTime(month.year, month.month + 1),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final label in labels)
                    Expanded(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.mutedForeground,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              for (var row = 0; row < rows; row++)
                Row(
                  children: [
                    for (var col = 0; col < 7; col++)
                      Expanded(
                        child: _cell(
                          context: context,
                          index: row * 7 + col,
                          lead: lead,
                          daysInMonth: daysInMonth,
                          month: month,
                          max: max,
                          today: today,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cell({
    required BuildContext context,
    required int index,
    required int lead,
    required int daysInMonth,
    required DateTime month,
    required int max,
    required DateTime today,
  }) {
    final dayNum = index - lead + 1;
    if (dayNum < 1 || dayNum > daysInMonth) return const SizedBox(height: 32);
    final day = DateTime(month.year, month.month, dayNum);
    final count = stats.activityByDay[day] ?? 0;
    final selected =
        selectedDay != null &&
        selectedDay!.year == day.year &&
        selectedDay!.month == day.month &&
        selectedDay!.day == day.day;
    final colors = Theme.of(context).colorScheme;
    final enabled = onDaySelected != null && !day.isAfter(today);
    final fill = selected
        ? colors.primary
        : count == 0
        ? Colors.transparent
        : colors.primary.withValues(alpha: .12 + .24 * count / max);
    void select() => onDaySelected?.call(day);
    return Semantics(
      selected: selected,
      button: enabled,
      onTap: enabled ? select : null,
      excludeSemantics: true,
      label:
          '${monthName(day.month)} $dayNum, ${day.year}, $count ${count == 1 ? 'play' : 'plays'}',
      child: PetalIconButton(
        onPressed: enabled ? select : null,
        icon: Padding(
          padding: const EdgeInsets.all(2),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(14),
              border: day == today && !selected
                  ? Border.all(color: colors.primary)
                  : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$dayNum',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: count > 0 || selected
                      ? FontWeight.w700
                      : FontWeight.w400,
                  color: selected
                      ? colors.primaryForeground
                      : day.isAfter(today)
                      ? colors.mutedForeground.withValues(alpha: .65)
                      : colors.foreground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String monthName(int month) {
    const names = [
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
    return names[month - 1];
  }
}
