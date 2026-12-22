import 'package:flutter_test/flutter_test.dart';
import 'package:focustrack/models/health_day.dart';
import 'package:focustrack/services/health_math.dart';

final _day = DateTime(2026, 12, 22);
DateTime _at(int hour, [int minute = 0, int day = 22]) =>
    DateTime(2026, 12, day, hour, minute);
PhoneUse _use(String app, DateTime start, int minutes) =>
    PhoneUse(app, start, start.add(Duration(minutes: minutes)));

void main() {
  final evening = _use('YouTube', _at(22, 30, 21), 50); // to 23:20
  final morning = _use('Clock', _at(7, 5), 10);

  test('the night runs from the last use to the first', () {
    final night = nightOf(_day, [evening, morning], now: _at(9))!;
    expect(night.start, _at(23, 20, 21));
    expect(night.end, _at(7, 5));
    expect(night.wakes, isEmpty);
  });

  test('waking up and using the phone is part of the night', () {
    final night = nightOf(_day, [
      evening,
      _use('Instagram', _at(3, 12), 4),
      _use('Clock', _at(5, 30), 1),
      morning,
    ], now: _at(9))!;
    expect(night.start, _at(23, 20, 21));
    expect(night.end, _at(7, 5));
    expect(night.wakes.map((w) => w.topApps.first), ['Instagram', 'Clock']);
    expect(night.asleepMs, (7 * 60 + 45 - 5) * 60000);
  });

  test('a long session in the middle splits the night', () {
    final night = nightOf(_day, [
      evening,
      _use('Netflix', _at(1), 90), // to 2:30
      morning,
    ], now: _at(9))!;
    expect(night.start, _at(2, 30));
  });

  test('no night before waking up, or from an afternoon away', () {
    expect(nightOf(_day, [evening], now: _at(4)), isNull);
    expect(
      nightOf(_day, [
        _use('A', _at(18, 5, 21), 5),
        _use('B', _at(21, 30, 21), 180),
        _use('C', _at(1), 700),
      ], now: _at(15)),
      isNull,
    );
  });

  test('a long evening without the phone does not hide the night', () {
    for (final lastLook in [48, 5]) {
      final night = nightOf(_day, [
        _use('A', _at(18, 5, 21), 5),
        _use('YouTube', _at(22, 45, 21), lastLook),
        _use('Instagram', _at(3, 12), 4),
        _use('Clock', _at(7, 4), 6),
      ], now: _at(9))!;
      expect(night.start, _at(22, 45, 21).add(Duration(minutes: lastLook)));
      expect(night.end, _at(7, 4));
      expect(night.wakes, hasLength(1));
    }
  });

  test('a watch is believed over the phone', () {
    final night = nightOf(
      _day,
      [evening, _use('Instagram', _at(3, 12), 4), morning],
      now: _at(9),
      measured: [
        MeasuredSleep(
          start: _at(23, 50, 21),
          end: _at(6, 40),
          asleepMs: 6 * 3600000,
        ),
        MeasuredSleep(start: _at(6, 50), end: _at(7), asleepMs: 600000),
      ],
    )!;
    expect(night.asleepMs, 6 * 3600000);
    expect(night.wakes, hasLength(1));
  });

  test('walks are found, with the apps used on the way', () {
    final steps = {
      for (var m = 600; m < 612; m++) m: 100,
      // Waiting at a crossing.
      for (var m = 614; m < 620; m++) m: 100,
      // To the kitchen.
      for (var m = 700; m < 703; m++) m: 80,
      // Pottering about.
      for (var m = 800; m < 830; m++) m: 12,
    };
    final walks = walksOf(_day, steps, [
      _use('Spotify', _at(9, 55), 10), // 5 of its 10 minutes
      _use('Maps', _at(10, 10), 1),
      _use('Mail', _at(11), 5),
    ]);
    expect(walks, hasLength(1));
    expect(walks.single.start, _at(10));
    expect(walks.single.end, _at(10, 20));
    expect(walks.single.steps, 1800);
    expect(walks.single.apps, {'Spotify': 300000, 'Maps': 60000});
  });

  test('breaks leave out the night and count the one going on', () {
    final s = HealthSummary.of(_day, [
      evening,
      morning,
      _use('Mail', _at(9), 10),
      _use('Mail', _at(9, 12), 3), // the same pick-up
      _use('Chat', _at(12), 5),
    ], now: _at(12, 45));
    expect(s.pickups, 3);
    expect(s.breaks.map((b) => (b.start, b.end)), [
      (_at(9, 15), _at(12)),
      (_at(7, 15), _at(9)),
      (_at(12, 5), _at(12, 45)),
    ]);
  });

  test('a health day survives being stored', () {
    final day = HealthDay(
      day: _day,
      stepsByMinute: const {600: 90},
      steps: 90,
      hrv: 41.5,
      heartResting: 58,
      sleep: [MeasuredSleep(start: _at(0), end: _at(7), asleepMs: 1)],
      workouts: [Workout(name: 'Walking', start: _at(10), end: _at(11))],
      sources: const ['Samsung Health'],
    );
    final json = day.toJson();
    expect(HealthDay.fromJson(json).toJson(), json);
    expect(HealthDay.fromJson({'day': 0}).steps, 0);
  });

  test('usual times average across midnight', () {
    final usual = usualTime([_at(23, 0, 20), _at(1, 0, 22)]);
    expect((usual.hour, usual.minute), (0, 0));
    final morning = usualTime([_at(7), _at(8)]);
    expect((morning.hour, morning.minute), (7, 30));
  });

  test('no phone use and no health data is an empty day', () {
    final day = DateTime(2026, 12, 22);
    final s = HealthSummary.of(day, const [], now: DateTime(2026, 12, 22, 4));
    expect(s.isEmpty, isTrue);
    expect(s.breaks, isEmpty);
    expect(s.night, isNull);
    expect(s.pickups, 0);
  });
}
