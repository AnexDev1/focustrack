import 'package:flutter_test/flutter_test.dart';
import 'package:focustrack/database/app_usage_database.dart';
import 'package:focustrack/services/tracking_engine.dart';

import 'support.dart';

void main() {
  late AppUsageDatabase db;
  late FakeTracker tracker;
  late TrackingEngine engine;
  late DateTime now;
  late TrackingSnapshot last;

  setUp(() {
    db = memoryDatabase();
    tracker = FakeTracker();
    now = DateTime(2026, 12, 21, 9);
    engine = TrackingEngine(
      db: db,
      tracker: tracker,
      clock: () => now,
      onSnapshot: (s) => last = s,
    );
  });
  tearDown(() => db.close());

  /// Ticks once a second. While [idle], the time since last input grows.
  Future<void> run(Duration time, {bool idle = false}) async {
    for (var i = 0; i < time.inSeconds; i++) {
      now = now.add(const Duration(seconds: 1));
      tracker.idle = idle
          ? tracker.idle + const Duration(seconds: 1)
          : Duration.zero;
      await engine.tick();
    }
  }

  Future<Map<String, int>> seconds() async {
    final result = <String, int>{};
    for (final s in await db.getAllSessions()) {
      result[s.appName] = (result[s.appName] ?? 0) + s.durationMs ~/ 1000;
    }
    return result;
  }

  const minute = Duration(minutes: 1);

  test('time away is removed back to the last input', () async {
    await engine.tick();
    await run(minute * 10);
    await run(minute * 60, idle: true);
    expect(last.status, TrackingStatus.away);
    await run(minute * 5);
    await engine.stop();
    expect((await seconds())['Code'], closeTo(15 * 60, 2));
  });

  test('a short pause to read is kept', () async {
    await engine.tick();
    await run(minute);
    await run(minute * 2, idle: true);
    await run(minute);
    await engine.stop();
    expect(await seconds(), {'Code': 240});
    expect(await db.getAllSessions(), hasLength(1));
  });

  test('a popup while away is not counted', () async {
    await engine.tick();
    await run(minute * 5);
    await run(minute, idle: true);
    tracker.window = FakeTracker.app('Updater');
    await run(minute * 10, idle: true);
    await engine.stop();
    expect(await seconds(), {'Code': 300});
  });

  test('sound from the app in front counts, until it stops', () async {
    tracker.window = FakeTracker.app('Chrome');
    tracker.playing = true;
    await engine.tick();
    await run(minute * 40, idle: true);
    expect(last.status, TrackingStatus.watching);
    tracker.playing = false;
    await run(minute * 30, idle: true);
    expect(last.status, TrackingStatus.away);
    await engine.stop();
    expect((await seconds())['Chrome'], closeTo(40 * 60, 6));
  });

  test('sound left on overnight stops counting after 3 hours', () async {
    tracker.playing = true;
    await engine.tick();
    await run(const Duration(hours: 5), idle: true);
    await engine.stop();
    expect((await seconds())['Code'], closeTo(3 * 3600, 6));
  });

  test('locking ends the session at once', () async {
    await engine.tick();
    await run(minute);
    tracker.window = FakeTracker.app('LockApp', lock: true);
    await run(minute * 2);
    expect(last.status, TrackingStatus.locked);
    await engine.stop();
    expect((await seconds())['Code'], closeTo(60, 1));
  });

  test('sleep is not counted', () async {
    await engine.tick();
    await run(minute);
    now = now.add(const Duration(hours: 8));
    await engine.tick();
    await run(minute);
    await engine.stop();
    expect(await seconds(), {'Code': 120});
  });

  test('the clock moving backwards never creates negative time', () async {
    await engine.tick();
    await run(minute);
    now = now.subtract(const Duration(hours: 1));
    await engine.tick();
    await run(minute);
    await engine.stop();
    expect(await seconds(), {'Code': 120});
  });

  test('Alt+Tab does not split a session, a long overlay ends it', () async {
    await engine.tick();
    await run(minute);
    tracker.window = null;
    await run(const Duration(seconds: 2));
    tracker.window = FakeTracker.app('Code');
    await run(minute);
    expect(await db.getAllSessions(), hasLength(1));
    tracker.window = null;
    await run(minute);
    await engine.stop();
    expect((await seconds())['Code'], closeTo(123, 1));
  });

  test('switching apps shares the time exactly', () async {
    await engine.tick();
    for (var i = 0; i < 20; i++) {
      tracker.window = FakeTracker.app(i.isEven ? 'Code' : 'Chrome');
      await run(const Duration(seconds: 7));
    }
    await engine.stop();
    final s = await seconds();
    expect(s['Code']! + s['Chrome']!, 140);
  });

  test('a crash loses at most a few seconds', () async {
    await engine.tick();
    await run(minute * 2);
    // No stop(): the process died. A new engine starts later.
    now = now.add(const Duration(hours: 1));
    final next = TrackingEngine(db: db, tracker: tracker, clock: () => now);
    await next.recover();
    expect(await db.getActiveSession(), isNull);
    expect((await seconds())['Code'], inInclusiveRange(115, 120));
  });
}
