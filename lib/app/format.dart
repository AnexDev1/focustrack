import 'package:flutter/material.dart';

/// "9:05" or "9:05 AM", as the device is set.
String formatTime(BuildContext context, DateTime t) =>
    formatMinute(context, t.hour * 60 + t.minute, short: false);

/// Minutes since midnight as a time. [short] drops ":00" from "7:00 AM".
String formatMinute(BuildContext context, int minute, {bool short = true}) {
  final is24 = MediaQuery.alwaysUse24HourFormatOf(context);
  final text = MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay(hour: minute ~/ 60 % 24, minute: minute % 60),
    alwaysUse24HourFormat: is24,
  );
  return short && !is24 ? text.replaceAll(':00', '') : text;
}

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String weekdayName(DateTime d) => _weekdays[d.weekday - 1];
String weekdayShort(DateTime d) => weekdayName(d).substring(0, 3);

/// "just now", "5 min ago", "at 9:05 AM", "yesterday".
String ago(BuildContext context, DateTime t, DateTime now) {
  final d = now.difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inHours < 12) return 'at ${formatTime(context, t)}';
  return d.inDays <= 1 ? 'yesterday' : '${d.inDays} days ago';
}
