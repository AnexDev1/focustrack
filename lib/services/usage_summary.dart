import 'dart:math';

import 'package:focustrack/database/app_usage_database.dart';
import 'package:focustrack/models/app_category.dart';
import 'package:focustrack/models/usage_group.dart';
import 'package:focustrack/services/session_math.dart';

/// "3h 5m", "42m", "under 1m", "0m".
String formatDuration(int ms) {
  final minutes = ms ~/ 60000;
  if (ms <= 0) return '0m';
  if (minutes == 0) return 'under 1m';
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return '${m}m';
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

class AppTotal {
  final String name;
  final AppCategory category;
  int ms = 0;
  int sessions = 0;
  int longestMs = 0;

  AppTotal(this.name) : category = AppCategoryExtension.fromAppName(name);

  void add(AppUsageSession s) {
    ms += s.durationMs;
    sessions++;
    longestMs = max(longestMs, s.durationMs);
  }
}

typedef UsageWeek = ({DateTime from, DateTime to, Map<String, int> apps});

/// Time per app between [from] and [first], the day the single sessions
/// begin, out of weekly totals that may overlap both.
Map<String, int> earlierUse(
  Iterable<UsageWeek> weeks,
  Iterable<AppUsageSession> sessions, {
  required DateTime from,
  required DateTime first,
}) {
  final out = <String, int>{};
  for (final w in weeks) {
    if (!w.from.isBefore(first) || !w.to.isAfter(from)) continue;
    final before = w.to.isBefore(first) ? w.to : first;
    final start = w.from.isBefore(from) ? from : w.from;
    // A week that began before the period counts for its share of days.
    final share =
        before.difference(start).inMinutes /
        max(1, before.difference(w.from).inMinutes);
    final known = <String, int>{};
    for (final s in sessions) {
      if (s.startTime.isBefore(w.to)) {
        known[s.appName] = (known[s.appName] ?? 0) + s.durationMs;
      }
    }
    w.apps.forEach((app, ms) {
      final earlier = ((ms - (known[app] ?? 0)) * share).round();
      if (earlier >= 60000) out[app] = (out[app] ?? 0) + earlier;
    });
  }
  return out;
}

List<AppTotal> totalsByApp(Iterable<AppUsageSession> sessions) {
  final apps = <String, AppTotal>{};
  for (final s in sessions) {
    apps.putIfAbsent(s.appName, () => AppTotal(s.appName)).add(s);
  }
  return apps.values.toList()..sort((a, b) => b.ms.compareTo(a.ms));
}

Map<UsageGroup, int> totalsByGroup(Iterable<AppUsageSession> sessions) {
  final totals = {for (final g in UsageGroup.values) g: 0};
  for (final s in sessions) {
    final g = AppCategoryExtension.fromAppName(s.appName).group;
    totals[g] = totals[g]! + s.durationMs;
  }
  return totals;
}

/// Everything the Today screen shows about one day.
class DayUsage {
  final List<AppTotal> apps;
  final Map<UsageGroup, int> groups;
  final int totalMs;

  /// For each hour of the day, the time in each app.
  final List<Map<String, int>> hours;

  /// Times the app in front changed.
  final int switches;

  DayUsage._(this.apps, this.groups, this.totalMs, this.hours, this.switches);

  bool get isEmpty => totalMs == 0;

  /// [sessions] must already be cut to the day.
  factory DayUsage(Iterable<AppUsageSession> all) {
    final sessions = [
      for (final s in all)
        if (s.durationMs > 0) s,
    ]..sort((a, b) => a.startTime.compareTo(b.startTime));

    final hours = List.generate(24, (_) => <String, int>{});
    var switches = 0;
    for (final (i, s) in sessions.indexed) {
      if (i > 0 && s.appName != sessions[i - 1].appName) switches++;
      s.msByHour.forEach((hour, ms) {
        final apps = hours[hour.hour];
        apps[s.appName] = (apps[s.appName] ?? 0) + ms;
      });
    }
    return DayUsage._(
      totalsByApp(sessions),
      totalsByGroup(sessions),
      sessions.fold(0, (sum, s) => sum + s.durationMs),
      hours,
      switches,
    );
  }
}

/// Average screen time by this time of day, over the used days among the
/// [days] before [day]. Null with fewer than three, which isn't "usual" yet.
int? usualMs(
  Iterable<AppUsageSession> sessions, {
  required DateTime day,
  required Duration until,
  int days = 14,
}) {
  final totals = <int>[];
  for (var ago = 1; ago <= days; ago++) {
    final from = DateTime(day.year, day.month, day.day - ago);
    final to = from.add(until);
    var used = false;
    var ms = 0;
    for (final s in sessions) {
      if (s.clippedTo(from, DateTime(from.year, from.month, from.day + 1)) ==
          null) {
        continue;
      }
      used = true;
      ms += s.clippedTo(from, to)?.durationMs ?? 0;
    }
    if (used) totals.add(ms);
  }
  if (totals.length < 3) return null;
  return totals.fold(0, (a, b) => a + b) ~/ totals.length;
}

class DayTotal {
  final DateTime day;
  final Map<UsageGroup, int> groups = {for (final g in UsageGroup.values) g: 0};
  DayTotal(this.day);

  int get totalMs => groups.values.fold(0, (a, b) => a + b);
}

/// One app's time in a period and in the same stretch before it.
typedef AppChange = ({String app, int ms, int before});

/// Several days up to today, compared with the same stretch before them.
class PeriodUsage {
  final List<DayTotal> days;
  final int totalMs, previousTotalMs;

  /// Average ms by weekday (0 = Monday) and hour.
  final List<List<int>> heat;

  /// Every app used in either stretch, biggest change first.
  final List<AppChange> changes;

  PeriodUsage._({
    required this.days,
    required this.totalMs,
    required this.previousTotalMs,
    required this.heat,
    required this.changes,
  });

  int get activeDays => days.where((d) => d.totalMs > 0).length;
  int get averageMs => activeDays == 0 ? 0 : totalMs ~/ activeDays;

  /// How far back sessions are needed for [count] days.
  static DateTime windowStart(DateTime now, int count) =>
      DateTime(now.year, now.month, now.day - (2 * count - 1));

  factory PeriodUsage(
    Iterable<AppUsageSession> sessions, {
    required DateTime now,
    required int count,
  }) {
    DateTime dayAt(int ago) => DateTime(now.year, now.month, now.day - ago);
    final days = [for (var i = count - 1; i >= 0; i--) DayTotal(dayAt(i))];
    final byDay = {for (final d in days) d.day: d};
    final first = days.first.day;
    // The earlier stretch ends at this same time of day.
    final previousEnd = DateTime(
      now.year,
      now.month,
      now.day - count,
      now.hour,
      now.minute,
      now.second,
    );

    final heat = List.generate(7, (_) => List.filled(24, 0));
    final current = <String, int>{}, before = <String, int>{};
    void add(Map<String, int> to, String app, int ms) =>
        to[app] = (to[app] ?? 0) + ms;

    for (final s in sessions) {
      final group = AppCategoryExtension.fromAppName(s.appName).group;
      s.msByDay.forEach((day, ms) {
        final total = byDay[day];
        if (total == null) return;
        total.groups[group] = total.groups[group]! + ms;
        add(current, s.appName, ms);
      });
      final earlier = s.clippedTo(dayAt(2 * count - 1), previousEnd);
      if (earlier != null) add(before, s.appName, earlier.durationMs);
      if (s.spanEnd.isAfter(first)) {
        s.msByHour.forEach((hour, ms) {
          if (!hour.isBefore(first)) heat[hour.weekday - 1][hour.hour] += ms;
        });
      }
    }

    final seen = List.filled(7, 0);
    for (final d in days) {
      if (d.totalMs > 0) seen[d.day.weekday - 1]++;
    }
    for (var w = 0; w < 7; w++) {
      if (seen[w] < 2) continue;
      for (var h = 0; h < 24; h++) {
        heat[w][h] ~/= seen[w];
      }
    }

    return PeriodUsage._(
      days: days,
      totalMs: days.fold(0, (a, d) => a + d.totalMs),
      previousTotalMs: before.values.fold(0, (a, b) => a + b),
      heat: heat,
      changes:
          [
            for (final app in {...current.keys, ...before.keys})
              (app: app, ms: current[app] ?? 0, before: before[app] ?? 0),
          ]..sort(
            (a, b) =>
                (b.ms - b.before).abs().compareTo((a.ms - a.before).abs()),
          ),
    );
  }

  /// The two hours in a row with the most time across the week, as the
  /// starting hour, or null without enough data.
  static int? peakHour(List<List<int>> heat) {
    var best = 0;
    int? at;
    for (var h = 0; h < 23; h++) {
      final ms = heat.fold(0, (sum, row) => sum + row[h] + row[h + 1]);
      if (ms > best) {
        best = ms;
        at = h;
      }
    }
    return best < 10 * 60000 ? null : at;
  }
}
