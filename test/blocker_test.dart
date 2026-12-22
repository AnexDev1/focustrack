import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focustrack/database/app_usage_database.dart';
import 'package:focustrack/models/block_rule.dart';
import 'package:focustrack/providers/blocker_provider.dart';
import 'package:focustrack/providers/database_provider.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/desktop_blocker.dart';
import 'package:focustrack/services/friend_lock.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // A Tuesday.
  DateTime at(int day, int hour, [int minute = 0]) =>
      DateTime(2026, 12, day, hour, minute);

  const always = BlockRule(id: 'x', name: 'X');
  BlockRule limit(int minutes) => BlockRule(
    id: 'x',
    name: 'X',
    when: BlockWhen.limit,
    limitMinutes: minutes,
  );
  BlockRule hours(int from, int to, Set<int> days) => BlockRule(
    id: 'x',
    name: 'X',
    when: BlockWhen.hours,
    from: from * 60,
    to: to * 60,
    days: days,
  );

  group('hours', () {
    test('within a day', () {
      final r = hours(9, 17, {2});
      expect(r.blocks(at(22, 8, 59), 0), isFalse);
      expect(r.blocks(at(22, 9), 0), isTrue);
      expect(r.blocks(at(22, 17), 0), isFalse);
      expect(r.blocks(at(23, 10), 0), isFalse);
    });
    test('past midnight belong to the day they start on', () {
      final r = hours(22, 7, {2});
      expect(r.blocks(at(22, 23), 0), isTrue);
      expect(r.blocks(at(23, 6, 59), 0), isTrue);
      expect(r.blocks(at(23, 7), 0), isFalse);
      expect(r.blocks(at(22, 6), 0), isFalse, reason: 'Monday night is off');
      expect(hours(22, 7, {7}).blocks(at(21, 6), 0), isTrue, reason: 'Sunday');
    });
  });

  test('a limit blocks once it is used up', () {
    expect(limit(30).blocks(at(22, 9), 30 * 60000 - 1), isFalse);
    expect(limit(30).blocks(at(22, 9), 30 * 60000), isTrue);
  });

  test('only stricter changes are free', () {
    expect(limit(30).isTightenedBy(limit(15)), isTrue);
    expect(limit(30).isTightenedBy(limit(31)), isFalse);
    expect(limit(30).isTightenedBy(always), isTrue);
    expect(always.isTightenedBy(limit(1)), isFalse);
    expect(always.isTightenedBy(hours(0, 23, {1})), isFalse);
    expect(limit(30).isTightenedBy(hours(0, 0, {1})), isFalse);
    expect(hours(9, 17, {1}).isTightenedBy(hours(9, 17, {1, 2})), isTrue);
    expect(hours(9, 17, {1, 2}).isTightenedBy(hours(9, 17, {1})), isFalse);
    expect(hours(9, 17, {1}).isTightenedBy(hours(9, 18, {1})), isFalse);
  });

  group('with a lock', () {
    late SharedPreferences prefs;
    late AppUsageDatabase db;
    late DateTime now;

    ProviderContainer open({bool android = false}) {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseInitializerProvider.overrideWith((ref) async => db),
          clockProvider.overrideWithValue(() => now),
          isAndroidProvider.overrideWithValue(android),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      db = memoryDatabase();
      now = at(22, 12);
    });
    tearDown(() => db.close());

    test('nothing can be loosened, before or after a restart', () async {
      final lock = await FriendLock.create('open sesame', friend: 'Sam');
      expect(prefs.getString('blocker') ?? '', isNot(contains('sesame')));
      final first = open().read(blockerProvider.notifier);
      await first.put([limit(30)]);
      await first.setLock(lock);

      final app = open();
      final blocker = app.read(blockerProvider.notifier);
      expect(app.read(blockerProvider).friend, 'Sam');
      expect(prefs.getString('blocker'), isNot(contains('sesame')));
      expect(() => blocker.put([limit(60)]), throwsA(isA<LockedError>()));
      expect(() => blocker.remove('x'), throwsA(isA<LockedError>()));
      expect(
        () => blocker.allow('x', now.add(const Duration(hours: 1))),
        throwsA(isA<LockedError>()),
      );
      expect(() => blocker.setLock(lock), throwsA(isA<LockedError>()));
      expect(
        () => blocker.removeLock(unlocked: false),
        throwsA(isA<LockedError>()),
      );
      await blocker.put([limit(10)]);
      expect(app.read(blockerProvider).rules.single.limitMinutes, 10);
    });

    test('guessing is slowed down, also across a restart', () async {
      await open()
          .read(blockerProvider.notifier)
          .setLock(await FriendLock.create('open sesame'));
      final blocker = open().read(blockerProvider.notifier);
      for (var i = 0; i < 5; i++) {
        expect(await blocker.check('guess $i'), PasswordResult.wrong);
      }
      final again = open().read(blockerProvider.notifier);
      expect(await again.check('open sesame'), PasswordResult.wait);
      now = now.add(const Duration(minutes: 1));
      expect(await again.check('guess'), PasswordResult.wrong);
      now = now.add(const Duration(minutes: 1));
      expect(await again.check('open sesame'), PasswordResult.wait);
      now = now.add(const Duration(minutes: 1));
      expect(await again.check('open sesame'), PasswordResult.correct);
    });

    test('the PC puts a blocked app away until it is allowed', () async {
      final tracker = FakeTracker();
      final putAway = <int>[];
      final app = open();
      final watch = Provider(
        (ref) => DesktopBlocker(ref, tracker: tracker, putAway: putAway.add),
      );
      final blocker = app.read(blockerProvider.notifier);
      await blocker.put(const [
        BlockRule(
          id: 'code',
          name: 'Code',
          when: BlockWhen.limit,
          limitMinutes: 30,
        ),
        BlockRule(id: 'task manager', name: 'Task Manager'),
      ]);

      Future<void> use(Duration length) => db.insertSession(
        AppUsageSessionsCompanion.insert(
          appName: 'Code',
          startTime: at(22, 9),
          endTime: Value(at(22, 9).add(length)),
          durationMs: length.inMilliseconds,
        ),
      );
      await use(const Duration(minutes: 29));
      await app.read(watch).check();
      expect(putAway, isEmpty);

      await use(const Duration(minutes: 1));
      now = now.add(const Duration(seconds: 6));
      await app.read(watch).check();
      expect(putAway, hasLength(1));
      expect(app.read(blockNoticeProvider)?.name, 'Code');

      await blocker.allow('code', now.add(const Duration(minutes: 15)));
      await app.read(watch).check();
      expect(putAway, hasLength(1));
      now = now.add(const Duration(minutes: 15));
      await app.read(watch).check();
      expect(putAway, hasLength(2));

      // Windows must stay usable, whatever the saved rules say.
      tracker.window = FakeTracker.app('Task Manager');
      await app.read(watch).check();
      expect(putAway, hasLength(2));
    });

    test('old phone limits become rules', () async {
      SharedPreferences.setMockInitialValues({
        'app_limits':
            '[{"appName":"Instagram","limitMinutes":45,"enabled":true},'
            '{"appName":"Chrome","limitMinutes":10,"enabled":false}]',
      });
      prefs = await SharedPreferences.getInstance();
      final sent = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('com.focustrack/blocker'),
            (call) async {
              sent.add(call.arguments as String);
              return null;
            },
          );
      final app = open(android: true);
      await app.read(blockerProvider.notifier).importOldLimits({
        'com.instagram.android': 'Instagram',
        'com.android.chrome': 'Chrome',
      });
      final rule = app.read(blockerProvider).rules.single;
      expect((rule.id, rule.limitMinutes), ('com.instagram.android', 45));
      expect(sent.single, contains('com.instagram.android'));
      expect(prefs.getString('app_limits'), isNull);
    });
  });
}
