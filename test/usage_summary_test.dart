import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:focustrack/database/app_usage_database.dart';
import 'package:focustrack/models/app_category.dart';
import 'package:focustrack/models/usage_group.dart';
import 'package:focustrack/services/usage_summary.dart';
import 'package:focustrack/services/window_tracker.dart';

import 'support.dart';

void main() {
  late AppUsageDatabase db;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> add(String app, DateTime start, Duration length) =>
      db.insertSession(
        AppUsageSessionsCompanion.insert(
          appName: app,
          startTime: start,
          endTime: Value(start.add(length)),
          durationMs: length.inMilliseconds,
        ),
      );

  const minute = 60000;

  Future<PeriodUsage> period(DateTime now, {int count = 7}) async =>
      PeriodUsage(
        await db.getSessionsInDateRange(
          PeriodUsage.windowStart(now, count),
          now,
        ),
        now: now,
        count: count,
      );

  test('a long session is spread over the hours it covers', () async {
    await add(
      'Code',
      DateTime(2026, 12, 21, 9, 50),
      const Duration(minutes: 90),
    );
    final p = await period(DateTime(2026, 12, 21, 18));
    final monday = p.heat[0];
    expect(
      [monday[9], monday[10], monday[11], monday[12]],
      [10 * minute, 60 * minute, 20 * minute, 0],
    );
  });

  test('a session past midnight is shared between both days', () async {
    await add('Code', DateTime(2026, 12, 20, 23, 30), const Duration(hours: 1));
    Future<int> total(int day) async => DayUsage(
      await db.getSessionsInDateRange(
        DateTime(2026, 12, day),
        DateTime(2026, 12, day + 1),
      ),
    ).totalMs;
    expect(await total(20), 30 * minute);
    expect(await total(21), 30 * minute);
    final p = await period(DateTime(2026, 12, 21, 12));
    expect(
      [for (final d in p.days.skip(5)) d.totalMs],
      [30 * minute, 30 * minute],
    );
  });

  test('usual is the average by this time on days with any use', () async {
    // Two hours by 11:00 and a long evening, on three of the days before.
    for (final d in [16, 18, 20]) {
      await add('Code', DateTime(2026, 12, d, 9), const Duration(hours: 4));
      await add('Code', DateTime(2026, 12, d, 18), const Duration(hours: 3));
    }
    final day = DateTime(2026, 12, 21);
    Future<int?> usual(Duration until) async => usualMs(
      await db.getSessionsInDateRange(DateTime(2026, 12, 7), day),
      day: day,
      until: until,
    );
    expect(await usual(const Duration(hours: 11)), 120 * minute);
    expect(await usual(const Duration(days: 1)), 420 * minute);
    // Too early to have used it is still a day that counts, as zero.
    expect(await usual(const Duration(hours: 6)), 0);
    await db.clearAllSessions();
    expect(await usual(const Duration(days: 1)), isNull);
  });

  test('periods are compared up to the same time of day', () async {
    // Monday to Monday: the earlier week ends at 10:00 on the 14th.
    await add('Code', DateTime(2026, 12, 14, 9), const Duration(hours: 8));
    await add('Code', DateTime(2026, 12, 21, 9), const Duration(hours: 1));
    final p = await period(DateTime(2026, 12, 21, 10));
    expect((p.totalMs, p.previousTotalMs), (60 * minute, 60 * minute));
    expect(p.changes, [(app: 'Code', ms: 60 * minute, before: 60 * minute)]);
  });

  test('a day knows its switches, groups and hours', () async {
    final day = DateTime(2026, 12, 21);
    DateTime at(int h, int m) => day.add(Duration(hours: h, minutes: m));
    await add('Code', at(9, 0), const Duration(minutes: 30));
    await add('Telegram', at(9, 30), const Duration(minutes: 1));
    await add('Figma', at(9, 31), const Duration(minutes: 20));
    await add('YouTube', at(9, 51), const Duration(minutes: 10));
    await add('Code', at(10, 1), const Duration(minutes: 40));
    final usage = DayUsage(
      await db.getSessionsInDateRange(day, DateTime(2026, 12, 22)),
    );
    expect(usage.switches, 4);
    expect(usage.groups[UsageGroup.leisure], 10 * minute);
    expect(usage.groups[UsageGroup.work], 90 * minute);
    expect(usage.hours[10], {'Code': 40 * minute, 'YouTube': 1 * minute});
  });

  test('a category the user picked wins over the automatic one', () {
    addTearDown(() => AppCategoryExtension.overrides = const {});
    AppCategoryExtension.overrides = {'youtube': AppCategory.work};
    expect(AppCategoryExtension.fromAppName('YouTube'), AppCategory.work);
  });

  test('durations read naturally', () {
    expect([0, 30000, minute, 60 * minute, 185 * minute].map(formatDuration), [
      '0m',
      'under 1m',
      '1m',
      '1h',
      '3h 5m',
    ]);
  });

  test('categories match whole words', () {
    AppCategory of(String name) => AppCategoryExtension.fromAppName(name);
    expect(of('1Password'), AppCategory.system);
    expect(of('Digital Clock'), isNot(AppCategory.development));
    expect(of('Barcode Scanner'), AppCategory.other);
    expect(of('Visual Studio Code'), AppCategory.development);
    expect(of('Notepad++'), AppCategory.development);
    expect(of('Notepad'), AppCategory.system);
    expect(of('Desktop'), AppCategory.system);
    expect(of('Telegram Desktop'), AppCategory.communication);
    expect(of('Docker Desktop'), AppCategory.development);
    expect(of('Microsoft Word'), AppCategory.work);
    expect(of('Google Chrome'), AppCategory.browser);
    expect(of('YouTube Music'), AppCategory.entertainment);
    expect(of('Microsoft Teams'), AppCategory.communication);
  });

  test('app names come from the program, not the document title', () {
    expect(
      resolveAppName('chrome', 'Telegram Web - Google Chrome'),
      'Google Chrome',
    );
    expect(resolveAppName('myeditor', 'Discord - notes'), 'Myeditor');
    expect(
      resolveAppName('PaintDotNet', 'cat.png', fileDescription: 'paint.net'),
      'paint.net',
    );
    expect(resolveAppName('javaw', 'World 1 - Minecraft'), 'Minecraft');
  });
}
