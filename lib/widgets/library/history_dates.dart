import 'package:flutter/cupertino.dart';

String historyDayLabel(BuildContext context, DateTime? day, {DateTime? now}) {
  if (day == null) return 'Date unavailable';
  day = DateTime(day.year, day.month, day.day);
  final today = now ?? DateTime.now();
  if (day == DateTime(today.year, today.month, today.day)) return 'Today';
  if (day == DateTime(today.year, today.month, today.day - 1))
    return 'Yesterday';
  final strings = CupertinoLocalizations.of(context);
  final date = strings.datePickerMediumDate(day).trim();
  return day.year == today.year
      ? date
      : '$date, ${strings.datePickerYear(day.year)}';
}

String historyTime(BuildContext context, DateTime timestamp) {
  final date = timestamp.toLocal();
  final strings = CupertinoLocalizations.of(context);
  final minute = strings.datePickerMinute(date.minute);
  if (MediaQuery.alwaysUse24HourFormatOf(context)) {
    return '${strings.datePickerHour(date.hour).padLeft(2, '0')}:$minute';
  }
  final hour = strings.datePickerHour(
    date.hour % 12 == 0 ? 12 : date.hour % 12,
  );
  return '$hour:$minute ${date.hour < 12 ? strings.anteMeridiemAbbreviation : strings.postMeridiemAbbreviation}';
}
