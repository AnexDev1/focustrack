import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/database/app_usage_database.dart';
import 'package:focustrack/providers/app_usage_provider.dart';
import 'package:focustrack/providers/database_provider.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/services/android_usage_service.dart';
import 'package:focustrack/services/health_math.dart';
import 'package:focustrack/services/session_math.dart';
import 'package:focustrack/services/usage_summary.dart';

/// A provider, so tests can show the phone version on a PC.
final isAndroidProvider = Provider<bool>((ref) => Platform.isAndroid);

/// The current time. Tests set it to a fixed afternoon.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

enum AppTab { today, trends, apps, health, blocker, settings }

final tabProvider = StateProvider<AppTab>((ref) => AppTab.today);

/// A page about one topic, over the tab it was opened from.
enum Topic { sleep, steps, breaks }

final topicProvider = StateProvider<Topic?>((ref) {
  // Choosing a tab closes it.
  ref.watch(tabProvider);
  return null;
});

/// The number Health's week shows. Kept here so a day without data, which has
/// other cards, doesn't put it back to sleep.
enum HealthMetric { sleep, steps, breaks, pickups }

final healthMetricProvider = StateProvider<HealthMetric>(
  (ref) => HealthMetric.sleep,
);

/// The day on the Today screen. Null follows today past midnight.
final selectedDayProvider = StateProvider<DateTime?>((ref) => null);

/// Whose time is on screen: 'desktop' or 'mobile'. The two aren't added up,
/// because phone and PC are often in use at the same moment.
final deviceProvider = StateProvider<String>(
  (ref) => ref.watch(isAndroidProvider) ? 'mobile' : 'desktop',
);

/// Whether there is anything to switch to.
final hasBothDevicesProvider = FutureProvider<bool>((ref) async {
  ref.listen(usageRevisionProvider, (_, _) => ref.invalidateSelf());
  final db = await ref.watch(databaseInitializerProvider.future);
  return await db.hasSource('desktop') && await db.hasSource('mobile');
});

final dayUsageProvider = FutureProvider.autoDispose.family<DayUsage, DateTime>((
  ref,
  day,
) async {
  ref.listen(usageRevisionProvider, (_, _) => ref.invalidateSelf());
  final device = ref.watch(deviceProvider);
  final db = await ref.watch(databaseInitializerProvider.future);
  return DayUsage(
    await db.getSessionsInDateRangeBySource(
      day,
      DateTime(day.year, day.month, day.day + 1),
      source: device,
    ),
  );
});

/// Screen time that is usual by this time of day. Null until there are enough
/// days to tell.
final usualProvider = FutureProvider.autoDispose.family<int?, DateTime>((
  ref,
  day,
) async {
  _refreshEveryMinute(ref);
  final device = ref.watch(deviceProvider);
  final db = await ref.watch(databaseInitializerProvider.future);
  final now = ref.read(clockProvider)();
  return usualMs(
    await db.getSessionsInDateRangeBySource(
      DateTime(day.year, day.month, day.day - 14),
      day,
      source: device,
    ),
    day: day,
    until: day == dayOf(now) ? now.difference(day) : const Duration(days: 1),
  );
});

/// Today's time on this device by lower-case app name, whichever device is on
/// screen. Limits are measured against it.
final ownTodayProvider = FutureProvider<Map<String, int>>((ref) async {
  ref.listen(usageRevisionProvider, (_, _) => ref.invalidateSelf());
  final db = await ref.watch(databaseInitializerProvider.future);
  return usedToday(
    db,
    ref.read(clockProvider)(),
    source: ref.watch(isAndroidProvider) ? 'mobile' : 'desktop',
  );
});

Future<Map<String, int>> usedToday(
  AppUsageDatabase db,
  DateTime now, {
  required String source,
}) async => {
  for (final a in totalsByApp(
    await db.getSessionsInDateRangeBySource(dayOf(now), now, source: source),
  ))
    a.name.trim().toLowerCase(): a.ms,
};

/// Longer periods read weeks of data, so they refresh once a minute.
void _refreshEveryMinute(Ref ref) {
  final timer = Timer(const Duration(minutes: 1), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
}

/// Days shown on Trends and Apps.
final periodDaysProvider = StateProvider<int>((ref) => 7);

final periodUsageProvider = FutureProvider.autoDispose.family<PeriodUsage, int>(
  (ref, count) async {
    _refreshEveryMinute(ref);
    final device = ref.watch(deviceProvider);
    ref.watch(settingsProvider.select((s) => s.categories));
    final db = await ref.watch(databaseInitializerProvider.future);
    final now = ref.read(clockProvider)();
    final sessions = await db.getSessionsInDateRangeBySource(
      PeriodUsage.windowStart(now, count),
      now,
      source: device,
    );
    return PeriodUsage(sessions, now: now, count: count);
  },
);

typedef AppsUsage = ({
  List<AppTotal> apps,

  /// The first recorded day, when that is later than the period's start.
  DateTime? since,

  /// Whether Android's weekly totals fill in the days before [since].
  bool filled,
});

final appTotalsProvider = FutureProvider.autoDispose.family<AppsUsage, int>((
  ref,
  count,
) async {
  _refreshEveryMinute(ref);
  final device = ref.watch(deviceProvider);
  ref.watch(settingsProvider.select((s) => s.categories));
  final db = await ref.watch(databaseInitializerProvider.future);
  final now = ref.read(clockProvider)();
  final from = DateTime(now.year, now.month, now.day - (count - 1));
  final sessions = await db.getSessionsInDateRangeBySource(
    from,
    now,
    source: device,
  );
  final apps = totalsByApp(sessions);
  final first = await db.firstUse(device);
  if (first == null || !dayOf(first).isAfter(from)) {
    return (apps: apps, since: null, filled: false);
  }
  final since = dayOf(first);
  if (device != 'mobile' || !ref.read(isAndroidProvider)) {
    return (apps: apps, since: since, filled: false);
  }
  final earlier = earlierUse(
    await AndroidUsageStatsService.getWeeks(from, now),
    sessions,
    from: from,
    first: since,
  );
  final byName = {for (final a in apps) a.name: a};
  earlier.forEach((name, ms) {
    byName.putIfAbsent(name, () => AppTotal(name)).ms += ms;
  });
  return (
    apps: byName.values.toList()..sort((a, b) => b.ms.compareTo(a.ms)),
    since: since,
    filled: earlier.isNotEmpty,
  );
});

/// One app's sessions over the last [appHistoryDays] days.
const appHistoryDays = 14;
final appHistoryProvider = FutureProvider.autoDispose
    .family<List<AppUsageSession>, String>((ref, app) async {
      ref.listen(usageRevisionProvider, (_, _) => ref.invalidateSelf());
      final device = ref.watch(deviceProvider);
      final db = await ref.watch(databaseInitializerProvider.future);
      final now = ref.read(clockProvider)();
      final sessions = await db.getSessionsInDateRangeBySource(
        DateTime(now.year, now.month, now.day - (appHistoryDays - 1)),
        now,
        source: device,
      );
      return [
        for (final s in sessions)
          if (s.appName == app) s,
      ];
    });

/// Screen time on each of the seven days ending on [day], or on today when
/// [day] is within the last week, so picking a day doesn't move the others.
final weekProvider = FutureProvider.autoDispose
    .family<List<(DateTime, int)>, DateTime>((ref, day) async {
      ref.listen(usageRevisionProvider, (_, _) => ref.invalidateSelf());
      final device = ref.watch(deviceProvider);
      final db = await ref.watch(databaseInitializerProvider.future);
      final today = dayOf(ref.read(clockProvider)());
      final weekAgo = DateTime(today.year, today.month, today.day - 7);
      final last = day.isAfter(weekAgo) ? today : day;
      final from = DateTime(last.year, last.month, last.day - 6);
      final totals = <DateTime, int>{};
      for (final s in await db.getSessionsInDateRangeBySource(
        from,
        DateTime(last.year, last.month, last.day + 1),
        source: device,
      )) {
        s.msByDay.forEach((d, ms) => totals[d] = (totals[d] ?? 0) + ms);
      }
      return [
        for (var i = 0; i < 7; i++)
          () {
            final d = DateTime(from.year, from.month, from.day + i);
            return (d, totals[d] ?? 0);
          }(),
      ];
    });

List<PhoneUse> _phoneUses(Iterable<AppUsageSession> sessions) => [
  for (final s in sessions)
    PhoneUse(
      s.appName,
      s.startTime,
      s.startTime.add(Duration(milliseconds: s.durationMs)),
    ),
];

/// The seven days ending on the last one, each worked out like Health's.
/// Always about the phone, on either device: that is what is carried around.
final healthWeekProvider = FutureProvider.autoDispose
    .family<List<(DateTime, HealthSummary)>, DateTime>((ref, day) async {
      ref.listen(usageRevisionProvider, (_, _) => ref.invalidateSelf());
      final db = await ref.watch(databaseInitializerProvider.future);
      final now = ref.read(clockProvider)();
      final today = dayOf(now);
      final weekAgo = DateTime(today.year, today.month, today.day - 7);
      final last = day.isAfter(weekAgo) ? today : day;
      DateTime at(int ago, [int hour = 0]) =>
          DateTime(last.year, last.month, last.day - ago, hour);
      final uses = _phoneUses(
        await db.getSessionsInDateRangeBySource(
          at(7, 12),
          at(-1),
          source: 'mobile',
        ),
      );
      return [
        for (var ago = 6; ago >= 0; ago--)
          (
            at(ago),
            HealthSummary.of(
              at(ago),
              [
                for (final u in uses)
                  if (u.end.isAfter(at(ago + 1, 12)) &&
                      u.start.isBefore(at(ago - 1)))
                    u,
              ],
              now: now,
              data: await db.getHealthDay(at(ago)),
            ),
          ),
      ];
    });

final healthProvider = FutureProvider.autoDispose
    .family<HealthSummary, DateTime>((ref, day) async {
      ref.listen(usageRevisionProvider, (_, _) => ref.invalidateSelf());
      final db = await ref.watch(databaseInitializerProvider.future);
      return HealthSummary.of(
        day,
        _phoneUses(
          await db.getSessionsInDateRangeBySource(
            DateTime(day.year, day.month, day.day - 1, 12),
            DateTime(day.year, day.month, day.day + 1),
            source: 'mobile',
          ),
        ),
        now: ref.read(clockProvider)(),
        data: await db.getHealthDay(day),
      );
    });
