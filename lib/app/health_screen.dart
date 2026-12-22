import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/app_icon.dart';
import 'package:focustrack/app/day_bars.dart';
import 'package:focustrack/app/format.dart';
import 'package:focustrack/app/phone_live.dart';
import 'package:focustrack/app/phone_tracking.dart';
import 'package:focustrack/app/today_screen.dart';
import 'package:focustrack/design/art.dart';
import 'package:focustrack/design/charts.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/tiles.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/models/health_day.dart';
import 'package:focustrack/models/usage_group.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/android_health.dart';
import 'package:focustrack/services/health_math.dart';
import 'package:focustrack/services/mobile_usage_sync.dart';
import 'package:focustrack/services/usage_summary.dart';

/// Sleep, walks, breaks and what a watch measured, for one day.
class HealthScreen extends ConsumerWidget {
  const HealthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dayOf(ref.watch(clockProvider)());
    final day = ref.watch(selectedDayProvider) ?? today;
    final android = ref.watch(isAndroidProvider);
    return ScreenBody(
      title: 'Health',
      trailing: DayPicker(day: day, today: today),
      onRefresh: android ? () => syncPhone(ref) : null,
      children: [
        const PhoneAccessNotice(),
        if (!android) ...[
          const Align(alignment: Alignment.centerLeft, child: OtherLiveLine()),
          const SizedBox(height: Space.m),
        ],
        const HealthAccessNotice(),
        Loaded(
          ref.watch(healthProvider(day)),
          onRetry: () => ref.invalidate(healthProvider(day)),
          builder: (data) => data.isEmpty
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Panel(
                      child: EmptyState(
                        title: 'Nothing for this day',
                        message: android
                            ? 'Sleep, walks and breaks show here as you carry '
                                  'your phone.'
                            : 'This comes from your phone. Connect it in Settings '
                                  'and it fills in by itself.',
                        action: android
                            ? null
                            : FilledButton(
                                onPressed: () =>
                                    ref.read(tabProvider.notifier).state =
                                        AppTab.settings,
                                child: const Text('Open Settings'),
                              ),
                      ),
                    ),
                    const SizedBox(height: Space.m),
                    HealthWeek(day: day),
                  ],
                )
              : _Cards(data: data, day: day, isToday: day == today),
        ),
        const SizedBox(height: Space.xl),
        const HealthGoals(),
      ],
    );
  }
}

/// Offers to read Health Connect until something may be read.
class HealthAccessNotice extends ConsumerWidget {
  const HealthAccessNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(healthAccessProvider).valueOrNull;
    if (access == null || access == HealthAccess.ready) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.l),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add steps and heart rate', style: context.text.heading),
            const SizedBox(height: Space.xs),
            Text(healthHelp, style: context.text.muted),
            const SizedBox(height: Space.l),
            FilledButton(
              onPressed: () => requestHealth(context),
              child: Text(
                access == HealthAccess.missing
                    ? 'Get Health Connect'
                    : 'Choose what to share',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> requestHealth(BuildContext context) async {
  if (await AndroidHealth.request() || !context.mounted) return;
  showMessage(
    context,
    "Health Connect didn't open. Look for it in your phone's Settings, under "
    'Security and privacy.',
  );
}

const healthHelp =
    'FocusTrack reads this from Health Connect, a free part of Android. Your '
    'phone counts steps by itself. For sleep and heart rate from a watch, '
    'open Samsung Health, then Settings, and share with Health Connect. '
    'FocusTrack only reads, and it stays on your own devices.';

class _Cards extends StatelessWidget {
  final HealthSummary data;
  final DateTime day;
  final bool isToday;
  const _Cards({required this.data, required this.day, required this.isToday});

  @override
  Widget build(BuildContext context) {
    final sleep = _Sleep(night: data.night, beforeSleepMs: data.beforeSleepMs);
    final movement = _Movement(data: data.data, walks: data.walks);
    final breaks = _Breaks(data: data, isToday: isToday);
    final body = data.data?.hasBody ?? false ? _Body(data: data.data!) : null;
    final week = HealthWeek(day: day);
    Widget stack(List<Widget?> cards) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, card) in cards.nonNulls.indexed) ...[
          if (i > 0) const SizedBox(height: Space.m),
          card,
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth < 860
          ? stack([sleep, week, movement, breaks, body])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: stack([sleep, movement])),
                const SizedBox(width: Space.m),
                Expanded(flex: 2, child: stack([week, breaks, body])),
              ],
            ),
    );
  }
}

/// The number of a card, in its coloured part.
class _Head extends StatelessWidget {
  final String title;
  final String? value;
  final String note;

  /// How much of the goal, or null without one.
  final double? goal;
  const _Head(this.title, {required this.value, required this.note, this.goal});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: OnTone.besideArt,
        child: Semantics(
          header: true,
          child: Text(title, style: OnTone.title(context)),
        ),
      ),
      const SizedBox(height: Space.s),
      if (value != null)
        Padding(
          padding: OnTone.besideArt,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value!, style: OnTone.big(context, size: 40)),
          ),
        )
      else
        const SizedBox(height: Space.xl),
      Padding(
        padding: OnTone.besideArt,
        child: Text(note, style: OnTone.body(context)),
      ),
      if (goal != null) ...[
        const SizedBox(height: Space.m),
        Row(
          children: [
            Expanded(
              child: ProgressBar(
                value: goal!,
                color: Colors.white,
                height: 8,
                track: Colors.white.withValues(alpha: 0.24),
              ),
            ),
            const SizedBox(width: Space.m),
            Text(
              '${(100 * goal!).round()}% of goal',
              style: context.text.caption.copyWith(color: Colors.white),
            ),
          ],
        ),
      ],
    ],
  );
}

class _Sleep extends ConsumerWidget {
  final Night? night;
  final int? beforeSleepMs;
  const _Sleep({required this.night, required this.beforeSleepMs});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(settingsProvider.select((s) => s.sleepGoal));
    final n = night;
    String time(DateTime t) => formatTime(context, t);
    if (n == null) {
      return const ToneCard(
        tone: TileTone.sleep,
        art: ArtKind.moon,
        child: _Head(
          'Sleep',
          value: null,
          note:
              'Shows after a night when your phone rested for at least '
              '3 hours.',
        ),
      );
    }
    return ToneHeadCard(
      tone: TileTone.sleep,
      art: ArtKind.moon,
      head: _Head(
        'Sleep',
        value: formatDuration(n.asleepMs),
        note: '${time(n.start)} to ${time(n.end)}',
        goal: goal == 0 ? null : n.asleepMs / (goal * 60000),
      ),
      onTap: () => ref.read(topicProvider.notifier).state = Topic.sleep,
      children: [SleepDetails(n, beforeSleepMs: beforeSleepMs)],
    );
  }
}

/// The night drawn out, with what interrupted it.
class SleepDetails extends StatelessWidget {
  final Night night;
  final int? beforeSleepMs;
  const SleepDetails(this.night, {super.key, required this.beforeSleepMs});

  @override
  Widget build(BuildContext context) {
    final n = night;
    String time(DateTime t) => formatTime(context, t);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _NightBar(n),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(time(n.start), style: context.text.caption),
            Text(time(n.end), style: context.text.caption),
          ],
        ),
        const SizedBox(height: Space.l),
        Text(
          n.wakes.isEmpty
              ? "You didn't use your phone during the night."
              : n.wakes.length == 1
              ? 'You woke up and used your phone once.'
              : 'You woke up and used your phone '
                    '${n.wakes.length} times.',
          style: context.text.body,
        ),
        for (final w in n.wakes)
          _AppsLine(
            time: time(w.start),
            apps: w.topApps,
            trailing: formatDuration(w.ms),
          ),
        if (n.measured?.deepMs != null || n.measured?.remMs != null) ...[
          const SizedBox(height: Space.l),
          Row(
            children: [
              if (n.measured!.deepMs != null)
                Expanded(
                  child: Figure(
                    'Deep sleep',
                    formatDuration(n.measured!.deepMs!),
                  ),
                ),
              if (n.measured!.remMs != null)
                Expanded(
                  child: Figure(
                    'REM sleep',
                    formatDuration(n.measured!.remMs!),
                  ),
                ),
            ],
          ),
        ],
        if (beforeSleepMs != null) ...[
          const SizedBox(height: Space.m),
          Text(
            beforeSleepMs! < 60000
                ? 'No phone in the hour before you fell asleep.'
                : 'On your phone for ${formatDuration(beforeSleepMs!)} in '
                      'the hour before you fell asleep.',
            style: context.text.body,
          ),
        ],
        const SizedBox(height: Space.m),
        Text(
          n.measured != null
              ? 'Measured by your watch or health app.'
              : 'Estimated from when you put your phone down at night and '
                    'picked it up in the morning.',
          style: context.text.caption,
        ),
      ],
    );
  }
}

/// The night from left to right, with the time on the phone cut out.
class _NightBar extends StatelessWidget {
  final Night night;
  const _NightBar(this.night);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final total = night.end.difference(night.start).inSeconds;
    return Semantics(
      label: '${night.wakes.length} interruptions',
      child: LayoutBuilder(
        builder: (context, box) => ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(8)),
          child: Container(
            height: 28,
            color: dark ? const Color(0xFF7A66E0) : TileTone.sleep.from,
            child: Stack(
              children: [
                for (final w in night.wakes)
                  Positioned(
                    left:
                        box.maxWidth *
                        w.start.difference(night.start).inSeconds /
                        total,
                    // A one minute look would otherwise be a hairline.
                    width: max(
                      5,
                      box.maxWidth *
                          w.end.difference(w.start).inSeconds /
                          total,
                    ),
                    top: 0,
                    bottom: 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.group(UsageGroup.browsing),
                        border: Border.symmetric(
                          vertical: BorderSide(color: c.surface, width: 1.5),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A time, the apps used then, and how long.
class _AppsLine extends StatelessWidget {
  final String time;
  final List<String> apps;
  final String trailing;
  const _AppsLine({
    required this.time,
    required this.apps,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.s),
    child: Row(
      children: [
        Text(time, style: context.text.duration),
        const SizedBox(width: Space.m),
        for (final a in apps.take(3)) ...[
          AppIcon(a, size: 20),
          const SizedBox(width: Space.xs),
        ],
        const SizedBox(width: Space.xs),
        Expanded(
          child: Text(
            apps.take(3).join(', '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.muted,
          ),
        ),
        const SizedBox(width: Space.s),
        Text(trailing, style: context.text.caption),
      ],
    ),
  );
}

class _Movement extends ConsumerWidget {
  final HealthDay? data;
  final List<Walk> walks;
  const _Movement({required this.data, required this.walks});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(settingsProvider.select((s) => s.stepGoal));
    final d = data;
    final numbers = MaterialLocalizations.of(context);
    return ToneHeadCard(
      tone: TileTone.move,
      art: ArtKind.steps,
      head: _Head(
        'Movement',
        value: d == null || d.steps == 0
            ? null
            : numbers.formatDecimal(d.steps),
        note: d == null || d.steps == 0
            ? 'No steps recorded on this day.'
            : [
                'steps',
                if ((d.distanceMeters ?? 0) >= 100)
                  '${(d.distanceMeters! / 1000).toStringAsFixed(1)} km',
                if ((d.activeCalories ?? 0) >= 1)
                  '${d.activeCalories!.round()} kcal',
                if ((d.floors ?? 0) >= 1)
                  '${d.floors!.round()} ${d.floors!.round() == 1 ? 'floor' : 'floors'}',
              ].join('  ·  '),
        goal: d == null || goal == 0 ? null : d.steps / goal,
      ),
      onTap: () => ref.read(topicProvider.notifier).state = Topic.steps,
      children: [MovementDetails(data: data, walks: walks)],
    );
  }
}

/// Steps through the day, and each walk with the apps used on it.
class MovementDetails extends StatelessWidget {
  final HealthDay? data;
  final List<Walk> walks;
  const MovementDetails({super.key, required this.data, required this.walks});

  @override
  Widget build(BuildContext context) {
    final d = data;
    final c = context.colors;
    final numbers = MaterialLocalizations.of(context);
    String time(DateTime t) => formatTime(context, t);
    final walkedMs = walks.fold(0, (ms, w) => ms + w.length.inMilliseconds);
    final onPhoneMs = walks.fold(0, (ms, w) => ms + w.phoneMs);
    final hours = List.filled(24, 0);
    d?.stepsByMinute.forEach((m, n) => hours[(m ~/ 60).clamp(0, 23)] += n);
    // A walk the watch saved as a workout is already in the list of walks.
    final workouts = [
      for (final w in d?.workouts ?? const <Workout>[])
        if (!walks.any(
          (k) => k.start.isBefore(w.end) && k.end.isAfter(w.start),
        ))
          w,
    ];
    final bar = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF5DBB63)
        : TileTone.move.from;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (d != null && d.steps > 0) ...[
          DayBars(
            height: 130,
            labels: [
              for (var h = 0; h < 24; h++)
                h % 6 == 0 ? formatMinute(context, h * 60) : '',
            ],
            parts: [
              for (final n in hours) [(bar, n)],
            ],
            count: true,
            describe: (h) =>
                '${formatMinute(context, h * 60)}: '
                '${numbers.formatDecimal(hours[h])} steps',
          ),
          Text(
            walks.isEmpty
                ? 'No walks of 5 minutes or more.'
                : 'Walked for ${formatDuration(walkedMs)}, '
                      '${onPhoneMs < 60000 ? 'without your phone' : '${formatDuration(onPhoneMs)} of it on your phone'}.',
            style: context.text.body,
          ),
        ],
        for (final w in walks) ...[
          const Divider(height: Space.xl),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Walk, ${time(w.start)} to ${time(w.end)}',
                  style: context.text.bodyStrong,
                ),
              ),
              Text(
                '${numbers.formatDecimal(w.steps)} steps',
                style: context.text.duration,
              ),
            ],
          ),
          const SizedBox(height: 2),
          if (w.phoneMs < 10000)
            Text("You didn't use your phone.", style: context.text.muted)
          else ...[
            Text(
              'On your phone for ${formatDuration(w.phoneMs)} of '
              '${formatDuration(w.length.inMilliseconds)}',
              style: context.text.muted,
            ),
            const SizedBox(height: Space.s),
            Wrap(
              spacing: Space.l,
              runSpacing: Space.s,
              children: [
                for (final e in w.apps.entries.take(4))
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon(e.key, size: 20),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${e.key}, ${formatDuration(e.value)}',
                          overflow: TextOverflow.ellipsis,
                          style: context.text.caption.copyWith(color: c.ink),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ],
        for (final w in workouts) ...[
          const Divider(height: Space.xl),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${w.name}, ${time(w.start)} to ${time(w.end)}',
                  style: context.text.bodyStrong,
                ),
              ),
              Text(
                formatDuration(w.end.difference(w.start).inMilliseconds),
                style: context.text.duration,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Breaks extends ConsumerWidget {
  final HealthSummary data;
  final bool isToday;
  const _Breaks({required this.data, required this.isToday});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final breaks = data.breaks;
    return ToneHeadCard(
      tone: TileTone.rest,
      art: ArtKind.mug,
      head: _Head(
        'Breaks from your phone',
        value: breaks.isEmpty ? null : formatDuration(data.longestBreakMs),
        note: breaks.isNotEmpty
            ? 'longest while awake'
            : isToday
            ? 'No break of 15 minutes yet today.'
            : 'No break of 15 minutes on this day.',
      ),
      onTap: () => ref.read(topicProvider.notifier).state = Topic.breaks,
      children: [
        for (final b in breaks.take(5))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${formatTime(context, b.start)} to '
                    '${formatTime(context, b.end)}',
                    style: context.text.body,
                  ),
                ),
                Text(
                  formatDuration(b.end.difference(b.start).inMilliseconds),
                  style: context.text.duration,
                ),
              ],
            ),
          ),
        if (breaks.isNotEmpty) const Divider(height: Space.xl),
        Row(
          children: [
            Expanded(child: Text('Times picked up', style: context.text.body)),
            Text('${data.pickups}', style: context.text.duration),
          ],
        ),
      ],
    );
  }
}

class _Body extends StatelessWidget {
  final HealthDay data;
  const _Body({required this.data});

  @override
  Widget build(BuildContext context) {
    final d = data;
    final figures = [
      if (d.heartResting != null)
        ('Resting heart rate', '${d.heartResting} bpm'),
      if (d.heartMin != null && d.heartMax != null)
        ('Lowest to highest', '${d.heartMin}–${d.heartMax} bpm'),
      if (d.hrv != null) ('Variability (HRV)', '${d.hrv!.round()} ms'),
      if (d.oxygen != null) ('Blood oxygen', '${d.oxygen!.round()}%'),
      if (d.breathing != null)
        ('Breathing', '${d.breathing!.round()} a minute'),
      if (d.systolic != null && d.diastolic != null)
        ('Blood pressure', '${d.systolic!.round()}/${d.diastolic!.round()}'),
      if (d.vo2max != null) ('VO₂ max', d.vo2max!.toStringAsFixed(1)),
      if (d.weightKg != null)
        ('Weight', '${d.weightKg!.toStringAsFixed(1)} kg'),
      if ((d.waterLitres ?? 0) > 0)
        ('Water', '${d.waterLitres!.toStringAsFixed(1)} l'),
      if ((d.totalCalories ?? 0) >= 1)
        ('Energy used', '${d.totalCalories!.round()} kcal'),
    ];
    return ToneHeadCard(
      tone: TileTone.body,
      art: ArtKind.heart,
      head: _Head(
        'Body',
        value: d.heartAverage != null ? '${d.heartAverage} bpm' : null,
        note: d.heartAverage != null
            ? 'average heart rate'
            : 'What your watch and health apps measured',
      ),
      children: [
        if (d.heartByHour.isNotEmpty) ...[
          Text('Heart rate by hour', style: context.text.caption),
          const SizedBox(height: Space.s),
          RangeBars(d.heartByHour, unit: 'bpm'),
          const SizedBox(height: Space.l),
        ],
        LayoutBuilder(
          builder: (context, box) => Wrap(
            runSpacing: Space.l,
            children: [
              for (final (label, value) in figures)
                SizedBox(width: box.maxWidth / 2, child: Figure(label, value)),
            ],
          ),
        ),
        if (d.hrv != null) ...[
          const SizedBox(height: Space.m),
          Text(
            'HRV often drops when you are stressed or tired. Compare it with '
            'your own other days, not with other people.',
            style: context.text.caption,
          ),
        ],
      ],
    );
  }
}

/// Seven days of one number, to see whether it is getting better. The chosen
/// day's number leads, so choosing a day or a tab always changes it.
class HealthWeek extends ConsumerStatefulWidget {
  final DateTime day;

  /// The numbers to choose from. The first shows when none was chosen.
  final List<HealthMetric> metrics;
  const HealthWeek({
    super.key,
    required this.day,
    this.metrics = HealthMetric.values,
  });

  @override
  ConsumerState<HealthWeek> createState() => _HealthWeekState();
}

class _HealthWeekState extends ConsumerState<HealthWeek> {
  late HealthMetric _metric = _all
      ? ref.read(healthMetricProvider)
      : widget.metrics.first;

  bool get _all => widget.metrics.length == HealthMetric.values.length;

  int _value(HealthSummary s) => switch (_metric) {
    HealthMetric.sleep => s.night?.asleepMs ?? 0,
    HealthMetric.steps => s.data?.steps ?? 0,
    HealthMetric.breaks => s.longestBreakMs,
    HealthMetric.pickups => s.pickups,
  };

  String _text(BuildContext context, int v) {
    final number = MaterialLocalizations.of(context).formatDecimal(v);
    return switch (_metric) {
      HealthMetric.sleep || HealthMetric.breaks => formatDuration(v),
      HealthMetric.steps => '$number steps',
      HealthMetric.pickups => '$number ${v == 1 ? 'time' : 'times'}',
    };
  }

  static const _names = {
    HealthMetric.sleep: 'Sleep',
    HealthMetric.steps: 'Steps',
    HealthMetric.breaks: 'Breaks',
    HealthMetric.pickups: 'Pick-ups',
  };

  String _nothing() => switch (_metric) {
    HealthMetric.sleep => 'No night recorded',
    HealthMetric.steps => 'No steps recorded',
    HealthMetric.breaks => 'No break of 15 minutes',
    HealthMetric.pickups => 'No phone use recorded',
  };

  @override
  Widget build(BuildContext context) => Panel(
    child: Loaded(
      ref.watch(healthWeekProvider(widget.day)),
      builder: (week) {
        final values = [for (final (_, s) in week) _value(s)];
        final had = values.where((v) => v > 0).toList();
        final nights = [for (final (_, s) in week) ?s.night];
        final today = dayOf(ref.watch(clockProvider)());
        final at = max(0, week.indexWhere((w) => w.$1 == widget.day));
        final dark = Theme.of(context).brightness == Brightness.dark;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('Seven days'),
            if (widget.metrics.length > 1) ...[
              const SizedBox(height: Space.s),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Segmented<HealthMetric>(
                  options: {for (final m in widget.metrics) m: _names[m]!},
                  value: _metric,
                  onChanged: (m) {
                    setState(() => _metric = m);
                    if (_all) ref.read(healthMetricProvider.notifier).state = m;
                  },
                ),
              ),
            ],
            const SizedBox(height: Space.l),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        week[at].$1 == today
                            ? 'Today'
                            : weekdayName(week[at].$1),
                        style: context.text.caption,
                      ),
                      Text(
                        values[at] == 0
                            ? _nothing()
                            : _text(context, values[at]),
                        style: values[at] == 0
                            ? context.text.heading
                            : context.text.figure.copyWith(fontSize: 24),
                      ),
                    ],
                  ),
                ),
                if (had.length > 1)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('Average', style: context.text.caption),
                      Text(
                        _text(
                          context,
                          had.fold(0, (a, b) => a + b) ~/ had.length,
                        ),
                        style: context.text.duration,
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: Space.m),
            PillBars(
              color: switch ((_metric, dark)) {
                (HealthMetric.sleep, true) => const Color(0xFF7A66E0),
                (HealthMetric.sleep, false) => TileTone.sleep.from,
                (HealthMetric.steps, true) => const Color(0xFF5DBB63),
                (HealthMetric.steps, false) => TileTone.move.from,
                (HealthMetric.breaks, true) => const Color(0xFFE5823F),
                (HealthMetric.breaks, false) => TileTone.rest.from,
                (HealthMetric.pickups, _) => null,
              },
              labels: [for (final (d, _) in week) weekdayShort(d)],
              values: values,
              selected: at,
              describe: (i) =>
                  '${weekdayName(week[i].$1)}: '
                  '${values[i] == 0 ? _nothing() : _text(context, values[i])}',
              onTap: (i) => ref.read(selectedDayProvider.notifier).state =
                  week[i].$1 == today ? null : week[i].$1,
            ),
            const SizedBox(height: Space.m),
            Text(switch (_metric) {
              HealthMetric.sleep when nights.length >= 3 =>
                'Usually asleep from '
                    '${formatTime(context, usualTime([for (final n in nights) n.start]))} to '
                    '${formatTime(context, usualTime([for (final n in nights) n.end]))}.',
              HealthMetric.sleep =>
                'After three nights this shows when you usually sleep.',
              HealthMetric.steps => 'Tap a day to see its steps and walks.',
              HealthMetric.breaks =>
                'The longest time away from your phone while awake.',
              HealthMetric.pickups =>
                'Times you picked up your phone after 5 minutes without it.',
            }, style: context.text.caption),
          ],
        );
      },
    ),
  );
}

/// What to aim for, and the bedtime reminder.
class HealthGoals extends ConsumerWidget {
  /// Only this topic's goals, or all of them.
  final Topic? topic;
  const HealthGoals({super.key, this.topic});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final set = ref.read(settingsProvider.notifier);
    final decimal = MaterialLocalizations.of(context).formatDecimal;
    Widget value(String text) => Text(text, style: context.text.muted);
    return SettingGroup(
      title: 'Goals and reminders',
      children: [
        if (topic != Topic.sleep)
          SettingRow(
            title: 'Steps a day',
            trailing: value(s.stepGoal == 0 ? 'Off' : decimal(s.stepGoal)),
            onTap: () async {
              final picked = await showChoice<int>(
                context,
                title: 'Steps a day',
                selected: s.stepGoal,
                options: {
                  0: 'No goal',
                  for (final n in const [4000, 6000, 8000, 10000, 12000, 15000])
                    n: decimal(n),
                },
              );
              if (picked != null) set.setStepGoal(picked);
            },
          ),
        if (topic != Topic.steps)
          SettingRow(
            title: 'Sleep a night',
            trailing: value(
              s.sleepGoal == 0 ? 'Off' : formatDuration(s.sleepGoal * 60000),
            ),
            onTap: () async {
              final picked = await showChoice<int>(
                context,
                title: 'Sleep a night',
                selected: s.sleepGoal,
                options: {
                  0: 'No goal',
                  for (var m = 360; m <= 600; m += 30)
                    m: formatDuration(m * 60000),
                },
              );
              if (picked != null) set.setSleepGoal(picked);
            },
          ),
        if (topic != Topic.steps && ref.watch(isAndroidProvider))
          SettingRow(
            title: 'Bedtime',
            detail: 'Reminds you half an hour before to put your phone down.',
            trailing: value(
              s.bedtime < 0
                  ? 'Off'
                  : formatMinute(context, s.bedtime, short: false),
            ),
            onTap: () async {
              final picked = await showChoice<int>(
                context,
                title: 'Bedtime',
                selected: s.bedtime,
                options: {
                  -1: 'No reminder',
                  for (var m = 20 * 60; m <= 26 * 60; m += 30)
                    m % 1440: formatMinute(context, m % 1440, short: false),
                },
              );
              if (picked != null) set.setBedtime(picked);
            },
          ),
      ],
    );
  }
}
