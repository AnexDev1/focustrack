import 'dart:math';

import 'package:focustrack/models/health_day.dart';

/// A stretch of phone use: which app, from when to when.
class PhoneUse {
  final String app;
  final DateTime start, end;
  const PhoneUse(this.app, this.start, this.end);

  int overlapMs(DateTime from, DateTime to) => max(
    0,
    (end.isBefore(to) ? end : to)
        .difference(start.isAfter(from) ? start : from)
        .inMilliseconds,
  );
}

/// Uses with no more than [gap] between them, joined into one.
class UseBlock {
  final DateTime start;
  DateTime end;

  /// Time in each app.
  final Map<String, int> apps;
  UseBlock(this.start, this.end, this.apps);

  int get ms => apps.values.fold(0, (a, b) => a + b);
  List<String> get topApps =>
      (apps.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .map((e) => e.key)
          .toList();
}

List<UseBlock> joinUses(
  Iterable<PhoneUse> uses, {
  Duration gap = const Duration(minutes: 5),
}) {
  final sorted = uses.toList()..sort((a, b) => a.start.compareTo(b.start));
  final blocks = <UseBlock>[];
  for (final u in sorted) {
    final ms = u.end.difference(u.start).inMilliseconds;
    if (ms <= 0) continue;
    if (blocks.isEmpty || u.start.difference(blocks.last.end) > gap) {
      blocks.add(UseBlock(u.start, u.end, {}));
    } else if (u.end.isAfter(blocks.last.end)) {
      blocks.last.end = u.end;
    }
    final apps = blocks.last.apps;
    apps[u.app] = (apps[u.app] ?? 0) + ms;
  }
  return blocks;
}

class Night {
  final DateTime start, end;

  /// Phone use in between: the times you woke up and picked it up.
  final List<UseBlock> wakes;

  /// From a watch or health app, rather than worked out from phone use.
  final MeasuredSleep? measured;
  const Night({
    required this.start,
    required this.end,
    this.wakes = const [],
    this.measured,
  });

  /// Time asleep: without the time on the phone, or as measured.
  int get asleepMs =>
      measured?.asleepMs ??
      end.difference(start).inMilliseconds -
          wakes.fold(0, (sum, w) => sum + w.ms);
}

/// The night that ended on [day].
///
/// A measured night is used when there is one. Otherwise it is the longest
/// stretch without the phone between 6 PM and 2 PM, carried on across short
/// pick-ups, since someone who checks the time at 3 AM went back to sleep.
Night? nightOf(
  DateTime day,
  Iterable<PhoneUse> uses, {
  required DateTime now,
  List<MeasuredSleep> measured = const [],
}) {
  if (measured.isNotEmpty) {
    // The main sleep, not a nap.
    final m = measured.reduce((a, b) => a.asleepMs >= b.asleepMs ? a : b);
    return Night(
      start: m.start,
      end: m.end,
      measured: m,
      wakes: [
        for (final b in joinUses(uses))
          // Falling asleep and waking up with the phone aren't wake-ups.
          if (b.start.isAfter(m.start.add(const Duration(minutes: 15))) &&
              b.end.isBefore(m.end.subtract(const Duration(minutes: 5))))
            b,
      ],
    );
  }

  const wakeAtMost = Duration(minutes: 25);
  const restAtLeast = Duration(minutes: 45);
  const nightAtLeast = Duration(hours: 3);

  final from = DateTime(day.year, day.month, day.day - 1, 18);
  final to = DateTime(day.year, day.month, day.day, 14);
  final blocks = [
    for (final b in joinUses(uses))
      if (b.end.isAfter(from) && b.start.isBefore(to)) b,
  ];
  // Both ends must be seen: a gap that runs off the edge says only that the
  // phone was off, or that nothing was recorded.
  if (blocks.length < 2) return null;

  Duration rest(int i) => blocks[i + 1].start.difference(blocks[i].end);
  // Later in the morning, a quick look at the phone is simply being up.
  bool wokeUp(UseBlock b) =>
      b.end.difference(b.start) <= wakeAtMost &&
      (b.start.hour >= 22 || b.start.hour < 6);

  Night? best;
  for (var i = 0; i < blocks.length - 1; i++) {
    // An evening without the phone, before a last look at it, isn't sleep.
    final start = blocks[i].end;
    if (start.hour < 21 && start.hour >= 6 && i + 1 < blocks.length - 1) {
      if (wokeUp(blocks[i + 1])) continue;
    }
    var last = i;
    while (rest(last) >= restAtLeast &&
        last < blocks.length - 2 &&
        wokeUp(blocks[last + 1]) &&
        rest(last + 1) >= restAtLeast) {
      last++;
    }
    final night = Night(
      start: start,
      end: blocks[last + 1].start,
      wakes: blocks.sublist(i + 1, last + 1),
    );
    final length = night.end.difference(start);
    final middle = start.add(length ~/ 2);
    final atNight = middle.hour >= 22 || middle.hour < 11;
    if (length >= nightAtLeast &&
        atNight &&
        !night.end.isAfter(now) &&
        (best == null || night.asleepMs > best.asleepMs)) {
      best = night;
    }
  }
  return best;
}

class Walk {
  final DateTime start, end;
  final int steps;

  /// Phone use on the way, longest first. Empty if it stayed in the pocket.
  final Map<String, int> apps;
  const Walk(this.start, this.end, this.steps, this.apps);

  Duration get length => end.difference(start);
  int get phoneMs =>
      min(length.inMilliseconds, apps.values.fold(0, (a, b) => a + b));
}

/// Walks are stretches of at least 5 minutes at a walking pace. A stop of a
/// minute or two, as at a crossing, doesn't end one.
List<Walk> walksOf(
  DateTime day,
  Map<int, int> stepsByMinute,
  Iterable<PhoneUse> uses,
) {
  const pace = 50, stop = 2, atLeast = 5;
  final walks = <Walk>[];
  final brisk = [
    for (final e in stepsByMinute.entries)
      if (e.value >= pace) e.key,
  ]..sort();
  var i = 0;
  while (i < brisk.length) {
    var j = i;
    while (j + 1 < brisk.length && brisk[j + 1] - brisk[j] <= stop + 1) {
      j++;
    }
    final from = brisk[i], to = brisk[j] + 1;
    if (to - from >= atLeast) {
      // By calendar minute, so a clock change doesn't move the walk.
      final start = DateTime(day.year, day.month, day.day, 0, from);
      final end = DateTime(day.year, day.month, day.day, 0, to);
      final apps = <String, int>{};
      for (final u in uses) {
        final ms = u.overlapMs(start, end);
        if (ms > 0) apps[u.app] = (apps[u.app] ?? 0) + ms;
      }
      walks.add(
        Walk(
          start,
          end,
          [
            for (var m = from; m < to; m++) stepsByMinute[m] ?? 0,
          ].fold(0, (a, b) => a + b),
          Map.fromEntries(
            apps.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
          ),
        ),
      );
    }
    i = j + 1;
  }
  return walks;
}

/// Everything the Health screen shows about a day.
typedef Break = ({DateTime start, DateTime end});

/// Time away from the phone while awake, longest first.
///
/// One plain loop on purpose: written as nested list expressions, a release
/// build for Windows froze and crashed here whenever there was no phone use.
/// `flutter test` can't show that, so try a release build after changing it.
List<Break> _breaksOf(
  List<UseBlock> blocks,
  Night? night, {
  required DateTime now,
  required DateTime next,
}) {
  final breaks = <Break>[];
  void add(DateTime start, DateTime end) {
    final length = end.difference(start);
    if (length < const Duration(minutes: 15)) return;
    // Without a night to subtract, the longest gap would be the sleep.
    if (night == null && (start.hour < 5 || length.inHours >= 5)) return;
    breaks.add((start: start, end: end));
  }

  DateTime? last;
  for (final b in blocks) {
    // The day starts on waking, or with the first use.
    if (night != null && b.start.isBefore(night.end)) continue;
    if (last != null) add(last, b.start);
    last = b.end;
  }
  // The one going on now.
  if (last != null && now.isBefore(next)) add(last, now);
  breaks.sort(
    (a, b) => b.end.difference(b.start).compareTo(a.end.difference(a.start)),
  );
  return breaks;
}

class HealthSummary {
  final HealthDay? data;
  final Night? night;
  final List<Walk> walks;

  /// Time away from the phone while awake, longest first.
  final List<Break> breaks;

  /// Times the phone was picked up after at least 5 minutes without it.
  final int pickups;

  /// On the phone in the hour before falling asleep. Only known when a watch
  /// says when that was.
  final int? beforeSleepMs;
  const HealthSummary({
    required this.data,
    required this.night,
    required this.walks,
    required this.breaks,
    required this.pickups,
    this.beforeSleepMs,
  });

  int get longestBreakMs => breaks.isEmpty
      ? 0
      : breaks.first.end.difference(breaks.first.start).inMilliseconds;

  bool get isEmpty =>
      (data == null || data!.steps == 0 && !data!.hasBody) &&
      night == null &&
      pickups == 0;

  /// [uses] must reach back to the evening before [day].
  factory HealthSummary.of(
    DateTime day,
    Iterable<PhoneUse> uses, {
    required DateTime now,
    HealthDay? data,
  }) {
    final next = DateTime(day.year, day.month, day.day + 1);
    final night = nightOf(
      day,
      uses,
      now: now,
      measured: data?.sleep ?? const [],
    );
    final blocks = joinUses([
      for (final u in uses)
        if (u.end.isAfter(day) && u.start.isBefore(next)) u,
    ]);
    return HealthSummary(
      data: data,
      night: night,
      walks: walksOf(day, data?.stepsByMinute ?? const {}, uses),
      breaks: _breaksOf(blocks, night, now: now, next: next),
      pickups: blocks.length,
      beforeSleepMs: night?.measured == null
          ? null
          : uses.fold<int>(
              0,
              (sum, u) =>
                  sum +
                  u.overlapMs(
                    night!.start.subtract(const Duration(hours: 1)),
                    night.start,
                  ),
            ),
    );
  }
}

/// The average time of day, where 11 PM and 1 AM average to midnight.
DateTime usualTime(List<DateTime> times) {
  var x = 0.0, y = 0.0;
  for (final t in times) {
    final angle = 2 * pi * (t.hour * 60 + t.minute) / 1440;
    x += cos(angle);
    y += sin(angle);
  }
  final minute = (atan2(y, x) / (2 * pi) * 1440).round() % 1440;
  final day = times.last;
  return DateTime(day.year, day.month, day.day, 0, minute);
}
