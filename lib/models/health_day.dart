/// Health data for one day, as read from Health Connect on the phone.
/// Anything the phone or a watch didn't measure is empty or null.
class HealthDay {
  final DateTime day;

  /// Steps in each minute that had any, by minute of the day.
  final Map<int, int> stepsByMinute;
  final int steps;
  final double? distanceMeters;
  final double? activeCalories;

  /// Beats a minute.
  final int? heartAverage, heartMin, heartMax, heartResting;

  /// Heart rate variability (RMSSD) in milliseconds.
  final double? hrv;
  final double? oxygen;

  /// Lowest and highest heart rate in each hour that has any.
  final Map<int, (int, int)> heartByHour;
  final double? floors, totalCalories, waterLitres;

  /// Breaths a minute.
  final double? breathing;

  /// The newest of the last 30 days, since these aren't taken every day.
  final double? vo2max, weightKg, systolic, diastolic;
  final List<MeasuredSleep> sleep;
  final List<Workout> workouts;

  /// Names of the apps that supplied the data.
  final List<String> sources;

  const HealthDay({
    required this.day,
    this.stepsByMinute = const {},
    this.steps = 0,
    this.distanceMeters,
    this.activeCalories,
    this.heartAverage,
    this.heartMin,
    this.heartMax,
    this.heartResting,
    this.hrv,
    this.oxygen,
    this.heartByHour = const {},
    this.floors,
    this.totalCalories,
    this.waterLitres,
    this.breathing,
    this.vo2max,
    this.weightKg,
    this.systolic,
    this.diastolic,
    this.sleep = const [],
    this.workouts = const [],
    this.sources = const [],
  });

  bool get hasBody =>
      heartAverage != null ||
      heartResting != null ||
      hrv != null ||
      oxygen != null ||
      breathing != null ||
      vo2max != null ||
      weightKg != null ||
      systolic != null;

  Map<String, dynamic> toJson() => {
    'day': day.millisecondsSinceEpoch,
    'minutes': [
      for (final e in stepsByMinute.entries) [e.key, e.value],
    ],
    'steps': steps,
    'distance': distanceMeters,
    'calories': activeCalories,
    'heartAvg': heartAverage,
    'heartMin': heartMin,
    'heartMax': heartMax,
    'heartRest': heartResting,
    'hrv': hrv,
    'oxygen': oxygen,
    'heartHours': [
      for (final e in heartByHour.entries) [e.key, e.value.$1, e.value.$2],
    ],
    'floors': floors,
    'allCalories': totalCalories,
    'water': waterLitres,
    'breathing': breathing,
    'vo2max': vo2max,
    'weight': weightKg,
    'systolic': systolic,
    'diastolic': diastolic,
    'sleep': [for (final s in sleep) s.toJson()],
    'workouts': [for (final w in workouts) w.toJson()],
    'sources': sources,
  };

  factory HealthDay.fromJson(Map<String, dynamic> j) {
    double? real(String k) => (j[k] as num?)?.toDouble();
    int? whole(String k) => (j[k] as num?)?.round();
    List<T> list<T>(String k, T Function(Map<String, dynamic>) f) => [
      for (final e in (j[k] as List? ?? const [])) f(e as Map<String, dynamic>),
    ];
    return HealthDay(
      day: _time(j['day']),
      stepsByMinute: {
        for (final m in (j['minutes'] as List? ?? const []))
          ((m as List)[0] as num).toInt(): (m[1] as num).toInt(),
      },
      steps: whole('steps') ?? 0,
      distanceMeters: real('distance'),
      activeCalories: real('calories'),
      heartAverage: whole('heartAvg'),
      heartMin: whole('heartMin'),
      heartMax: whole('heartMax'),
      heartResting: whole('heartRest'),
      hrv: real('hrv'),
      oxygen: real('oxygen'),
      heartByHour: {
        for (final h in (j['heartHours'] as List? ?? const []))
          ((h as List)[0] as num).toInt(): (
            (h[1] as num).round(),
            (h[2] as num).round(),
          ),
      },
      floors: real('floors'),
      totalCalories: real('allCalories'),
      waterLitres: real('water'),
      breathing: real('breathing'),
      vo2max: real('vo2max'),
      weightKg: real('weight'),
      systolic: real('systolic'),
      diastolic: real('diastolic'),
      sleep: list('sleep', MeasuredSleep.fromJson),
      workouts: list('workouts', Workout.fromJson),
      sources: [for (final s in (j['sources'] as List? ?? const [])) '$s'],
    );
  }
}

DateTime _time(Object? ms) =>
    DateTime.fromMillisecondsSinceEpoch((ms as num).toInt());

/// Sleep recorded by a watch or a health app. It belongs to the day it ended.
class MeasuredSleep {
  final DateTime start, end;

  /// Time asleep, without the time awake in between.
  final int asleepMs;
  final int? deepMs, remMs;
  const MeasuredSleep({
    required this.start,
    required this.end,
    required this.asleepMs,
    this.deepMs,
    this.remMs,
  });

  Map<String, dynamic> toJson() => {
    'start': start.millisecondsSinceEpoch,
    'end': end.millisecondsSinceEpoch,
    'asleep': asleepMs,
    'deep': deepMs,
    'rem': remMs,
  };

  factory MeasuredSleep.fromJson(Map<String, dynamic> j) => MeasuredSleep(
    start: _time(j['start']),
    end: _time(j['end']),
    asleepMs: (j['asleep'] as num).toInt(),
    deepMs: (j['deep'] as num?)?.toInt(),
    remMs: (j['rem'] as num?)?.toInt(),
  );
}

class Workout {
  /// "Walking", "Running" and so on.
  final String name;
  final DateTime start, end;
  const Workout({required this.name, required this.start, required this.end});

  Map<String, dynamic> toJson() => {
    'name': name,
    'start': start.millisecondsSinceEpoch,
    'end': end.millisecondsSinceEpoch,
  };

  factory Workout.fromJson(Map<String, dynamic> j) => Workout(
    name: j['name'] as String,
    start: _time(j['start']),
    end: _time(j['end']),
  );
}
