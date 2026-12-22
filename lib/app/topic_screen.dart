import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/format.dart';
import 'package:focustrack/app/health_screen.dart';
import 'package:focustrack/design/art.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/icons.dart';
import 'package:focustrack/design/tiles.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/health_math.dart';
import 'package:focustrack/services/usage_summary.dart';

/// Sleep, steps or breaks on a page of its own.
class TopicScreen extends ConsumerWidget {
  final Topic topic;
  const TopicScreen(this.topic, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dayOf(ref.watch(clockProvider)());
    final day = ref.watch(selectedDayProvider) ?? today;
    final health = ref.watch(healthProvider(day));
    final phone = MediaQuery.sizeOf(context).width < Breakpoint.phone;
    final data = health.valueOrNull;
    void close() => ref.read(topicProvider.notifier).state = null;

    final (tone, art, title) = switch (topic) {
      Topic.sleep => (TileTone.sleep, ArtKind.moon, 'Sleep'),
      Topic.steps => (TileTone.move, ArtKind.steps, 'Steps'),
      Topic.breaks => (TileTone.rest, ArtKind.mug, 'Breaks'),
    };
    final (value, note, goal) = data == null
        ? (null, '', null)
        : _headline(context, ref, data, day == today);

    final hero = TopicHero(
      tone: tone,
      art: art,
      value: value,
      note: note,
      goal: goal,
      radius: phone
          ? const BorderRadius.vertical(bottom: Radius.circular(36))
          : Corner.card,
      padding: EdgeInsets.fromLTRB(
        Space.m,
        Space.s + (phone ? MediaQuery.viewPaddingOf(context).top : 0),
        Space.m,
        Space.xl,
      ),
      top: _Bar(title: title, day: day, today: today, onBack: close),
    );
    final cards = data == null
        ? const <Widget>[]
        : switch (topic) {
            Topic.sleep => _sleep(context, data, day),
            Topic.steps => _steps(context, data, day),
            Topic.breaks => _breaks(context, ref, data, day),
          };

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: phone
          ? SystemUiOverlayStyle.light.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
            )
          : SystemUiOverlayStyle.light,
      child: ListView(
        padding: EdgeInsets.only(
          bottom: Space.xl + MediaQuery.viewPaddingOf(context).bottom,
        ),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: phone ? double.infinity : 860,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: phone
                        ? EdgeInsets.zero
                        : const EdgeInsets.fromLTRB(
                            Space.l,
                            Space.xl,
                            Space.l,
                            0,
                          ),
                    child: hero,
                  ),
                  for (final card in cards)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Space.l,
                        Space.m,
                        Space.l,
                        0,
                      ),
                      child: card,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The page's number, what it means, and how much of the goal it is.
  (String?, String, double?) _headline(
    BuildContext context,
    WidgetRef ref,
    HealthSummary data,
    bool isToday,
  ) {
    final s = ref.watch(settingsProvider);
    final number = MaterialLocalizations.of(context).formatDecimal;
    switch (topic) {
      case Topic.sleep:
        final night = data.night;
        if (night == null) {
          return (
            null,
            'Shows after a night when your phone rested for at least 3 hours.',
            null,
          );
        }
        final goal = s.sleepGoal * 60000;
        final left = goal - night.asleepMs;
        return (
          formatDuration(night.asleepMs),
          goal == 0
              ? '${formatTime(context, night.start)} to '
                    '${formatTime(context, night.end)}'
              : left <= 0
              ? 'You reached your ${formatDuration(goal)} goal'
              : '${formatDuration(left)} short of your '
                    '${formatDuration(goal)} goal',
          goal == 0 ? null : night.asleepMs / goal,
        );
      case Topic.steps:
        final steps = data.data?.steps ?? 0;
        final left = s.stepGoal - steps;
        return (
          steps == 0 ? null : number(steps),
          steps == 0
              ? 'No steps recorded on this day.'
              : s.stepGoal == 0
              ? 'steps'
              : left <= 0
              ? 'You reached your goal of ${number(s.stepGoal)} steps'
              : '${number(left)} steps ${isToday ? 'to go' : 'short of your goal'}',
          s.stepGoal == 0 ? null : steps / s.stepGoal,
        );
      case Topic.breaks:
        return (
          data.breaks.isEmpty ? null : formatDuration(data.longestBreakMs),
          data.breaks.isEmpty
              ? 'No break of 15 minutes ${isToday ? 'yet today' : 'on this day'}.'
              : 'Your longest time away from your phone while awake',
          null,
        );
    }
  }

  List<Widget> _sleep(BuildContext context, HealthSummary data, DateTime day) {
    final night = data.night;
    return [
      if (night != null) ...[
        Facts(TileTone.sleep, [
          (AppIcons.moon, 'Fell asleep', formatTime(context, night.start)),
          (AppIcons.today, 'Woke up', formatTime(context, night.end)),
          (
            AppIcons.phone,
            night.wakes.length == 1 ? 'Phone check' : 'Phone checks',
            '${night.wakes.length}',
          ),
        ]),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('Your night'),
              const SizedBox(height: Space.m),
              SleepDetails(night, beforeSleepMs: data.beforeSleepMs),
            ],
          ),
        ),
      ],
      HealthWeek(day: day, metrics: const [HealthMetric.sleep]),
      const HealthGoals(topic: Topic.sleep),
    ];
  }

  List<Widget> _steps(BuildContext context, HealthSummary data, DateTime day) {
    final d = data.data;
    final walked = data.walks.fold(0, (ms, w) => ms + w.length.inMilliseconds);
    final facts = [
      if ((d?.distanceMeters ?? 0) >= 100)
        (
          AppIcons.walk,
          'Distance',
          '${(d!.distanceMeters! / 1000).toStringAsFixed(1)} km',
        ),
      if ((d?.activeCalories ?? 0) >= 1)
        (AppIcons.heart, 'Burned', '${d!.activeCalories!.round()} kcal'),
      if (walked > 0) (AppIcons.timer, 'Walking', formatDuration(walked)),
      if ((d?.floors ?? 0) >= 1)
        (AppIcons.up, 'Floors', '${d!.floors!.round()}'),
    ];
    return [
      const HealthAccessNotice(),
      if (facts.isNotEmpty) Facts(TileTone.move, facts.take(3).toList()),
      if (d != null && d.steps > 0)
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('Through the day'),
              const SizedBox(height: Space.m),
              MovementDetails(data: d, walks: data.walks),
            ],
          ),
        ),
      HealthWeek(day: day, metrics: const [HealthMetric.steps]),
      const HealthGoals(topic: Topic.steps),
    ];
  }

  List<Widget> _breaks(
    BuildContext context,
    WidgetRef ref,
    HealthSummary data,
    DateTime day,
  ) {
    final lengths = [
      for (final b in data.breaks) b.end.difference(b.start).inMilliseconds,
    ];
    final color = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFE5823F)
        : TileTone.rest.from;
    return [
      Facts(TileTone.rest, [
        (AppIcons.rest, 'Breaks', '${lengths.length}'),
        (
          AppIcons.timer,
          'Away in all',
          formatDuration(lengths.fold(0, (a, b) => a + b)),
        ),
        (AppIcons.phone, 'Picked up', '${data.pickups} times'),
      ]),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('Your day'),
            const SizedBox(height: Space.m),
            _DayStrip(
              day: day,
              night: data.night,
              breaks: data.breaks,
              now: ref.watch(clockProvider)(),
              breakColor: color,
            ),
          ],
        ),
      ),
      if (lengths.isNotEmpty)
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('Longest first'),
              const SizedBox(height: Space.s),
              for (final (i, b) in data.breaks.take(8).indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${formatTime(context, b.start)} to '
                              '${formatTime(context, b.end)}',
                              style: context.text.body,
                            ),
                          ),
                          Text(
                            formatDuration(lengths[i]),
                            style: context.text.duration,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ProgressBar(
                        value: lengths[i] / lengths.first,
                        color: color,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      HealthWeek(
        day: day,
        metrics: const [HealthMetric.breaks, HealthMetric.pickups],
      ),
    ];
  }
}

/// Back, the page's name, and the day, in white over the hero.
class _Bar extends ConsumerWidget {
  final String title;
  final DateTime day, today;
  final VoidCallback onBack;
  const _Bar({
    required this.title,
    required this.day,
    required this.today,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void go(int by) {
      final to = DateTime(day.year, day.month, day.day + by);
      ref.read(selectedDayProvider.notifier).state = to.isBefore(today)
          ? to
          : null;
    }

    final style = IconButton.styleFrom(
      foregroundColor: Colors.white,
      disabledForegroundColor: Colors.white.withValues(alpha: 0.35),
      minimumSize: const Size.square(44),
    );
    return Row(
      children: [
        IconButton(
          tooltip: 'Back',
          style: style.copyWith(
            backgroundColor: WidgetStatePropertyAll(
              Colors.white.withValues(alpha: 0.16),
            ),
          ),
          icon: const Icon(AppIcons.back, size: 20),
          onPressed: onBack,
        ),
        const SizedBox(width: Space.m),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.title.copyWith(
                color: Colors.white,
                fontSize: 22,
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Day before',
          style: style,
          icon: const Icon(AppIcons.back, size: 16),
          onPressed: () => go(-1),
        ),
        Text(
          day == today
              ? 'Today'
              : MaterialLocalizations.of(context).formatShortMonthDay(day),
          style: OnTone.title(context),
        ),
        IconButton(
          tooltip: 'Day after',
          style: style,
          icon: const Icon(AppIcons.forward, size: 16),
          onPressed: day == today ? null : () => go(1),
        ),
      ],
    );
  }
}

/// A day from midnight to midnight: asleep, on a break, or with the phone.
class _DayStrip extends StatelessWidget {
  final DateTime day, now;
  final Night? night;
  final List<({DateTime start, DateTime end})> breaks;
  final Color breakColor;
  const _DayStrip({
    required this.day,
    required this.now,
    required this.night,
    required this.breaks,
    required this.breakColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final next = DateTime(day.year, day.month, day.day + 1);
    final whole = next.difference(day).inSeconds;
    double at(DateTime t) =>
        t.difference(day).inSeconds.clamp(0, whole) / whole;
    final asleep = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF7A66E0)
        : TileTone.sleep.from;
    // Until waking there is nothing to say about the phone.
    final from = night?.end ?? day;
    final parts = [
      (c.accent.withValues(alpha: 0.35), from, now.isBefore(next) ? now : next),
      for (final b in breaks) (breakColor, b.start, b.end),
      if (night case final n?) (asleep, n.start, n.end),
    ];
    Widget key(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: context.text.caption),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) => ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            child: Container(
              height: 44,
              color: c.raised,
              child: Stack(
                children: [
                  for (final (color, start, end) in parts)
                    Positioned(
                      left: box.maxWidth * at(start),
                      width: box.maxWidth * (at(end) - at(start)),
                      top: 0,
                      bottom: 0,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1),
                        child: ColoredBox(color: color),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var h = 0; h < 24; h += 6)
              Expanded(
                child: Text(
                  formatMinute(context, h * 60),
                  style: context.text.caption,
                ),
              ),
          ],
        ),
        const SizedBox(height: Space.m),
        Wrap(
          spacing: Space.l,
          runSpacing: Space.xs,
          children: [
            if (night != null) key(asleep, 'Asleep'),
            key(breakColor, 'On a break'),
            key(c.accent.withValues(alpha: 0.35), 'With your phone'),
          ],
        ),
      ],
    );
  }
}
