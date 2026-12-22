import 'package:focustrack/database/app_usage_database.dart';

/// Helpers for attributing a session's time to the right hour, day or period.
///
/// A session's real extent is `startTime + durationMs`; `endTime` is only
/// informational and may be missing on rows written by older versions.
extension SessionSpan on AppUsageSession {
  DateTime get spanEnd => startTime.add(Duration(milliseconds: durationMs));

  /// The part of this session inside `[start, end)`, or null if there is none.
  AppUsageSession? clippedTo(DateTime start, DateTime end) {
    if (!startTime.isBefore(start) && !spanEnd.isAfter(end)) {
      return startTime.isBefore(end) ? this : null;
    }
    final from = startTime.isBefore(start) ? start : startTime;
    final to = spanEnd.isAfter(end) ? end : spanEnd;
    if (!from.isBefore(to)) return null;
    return copyWith(
      startTime: from,
      durationMs: to.difference(from).inMilliseconds,
    );
  }

  /// Splits this session at every local hour boundary (hour start -> ms).
  Map<DateTime, int> get msByHour => _split(
    (t) => DateTime(t.year, t.month, t.day, t.hour),
    // Going through the epoch keeps this moving forward across DST changes.
    (t) =>
        DateTime(t.year, t.month, t.day, t.hour).add(const Duration(hours: 1)),
  );

  /// Splits this session at every local midnight (day start -> ms).
  Map<DateTime, int> get msByDay => _split(
    (t) => DateTime(t.year, t.month, t.day),
    (t) => DateTime(t.year, t.month, t.day + 1),
  );

  Map<DateTime, int> _split(
    DateTime Function(DateTime) bucketOf,
    DateTime Function(DateTime) nextBoundary,
  ) {
    final result = <DateTime, int>{};
    final end = spanEnd;
    var cursor = startTime;
    while (cursor.isBefore(end)) {
      var next = nextBoundary(cursor);
      // Repeated hour when clocks go back: always make progress.
      if (!next.isAfter(cursor)) next = cursor.add(const Duration(hours: 1));
      final stop = next.isBefore(end) ? next : end;
      final key = bucketOf(cursor);
      result[key] = (result[key] ?? 0) + stop.difference(cursor).inMilliseconds;
      cursor = stop;
    }
    return result;
  }
}
