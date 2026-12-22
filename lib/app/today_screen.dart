import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/app_details.dart';
import 'package:focustrack/app/app_icon.dart';
import 'package:focustrack/app/app_row.dart';
import 'package:focustrack/app/day_bars.dart';
import 'package:focustrack/app/format.dart';
import 'package:focustrack/app/other_device.dart';
import 'package:focustrack/app/phone_live.dart';
import 'package:focustrack/app/phone_tracking.dart';
import 'package:focustrack/design/art.dart';
import 'package:focustrack/design/charts.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/icons.dart';
import 'package:focustrack/design/tiles.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/models/app_category.dart';
import 'package:focustrack/models/usage_group.dart';
import 'package:focustrack/providers/app_usage_provider.dart';
import 'package:focustrack/providers/blocker_provider.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/usage_summary.dart';

class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Rebuilding on new data also rolls "today" over at midnight.
    ref.watch(usageRevisionProvider);
    final now = ref.watch(clockProvider)();
    final today = dayOf(now);
    final day = ref.watch(selectedDayProvider) ?? today;
    final usage = ref.watch(dayUsageProvider(day));
    final isToday = day == today;

    return ScreenBody(
      // The other device's day starts at the top.
      key: ValueKey(ref.watch(deviceProvider)),
      title: isToday
          ? 'Today'
          : day == DateTime(today.year, today.month, today.day - 1)
          ? 'Yesterday'
          : weekdayName(day),
      trailing: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: Space.s,
        children: [
          const DeviceSwitch(),
          DayPicker(day: day, today: today),
        ],
      ),
      onRefresh: ref.watch(isAndroidProvider) ? () => syncPhone(ref) : null,
      children: [
        const PhoneAccessNotice(),
        Loaded(
          usage,
          onRetry: () => ref.invalidate(dayUsageProvider(day)),
          builder: (data) => _Day(usage: data, day: day, isToday: isToday),
        ),
      ],
    );
  }
}

/// Switches between PC and phone time, once both have some.
class DeviceSwitch extends ConsumerWidget {
  const DeviceSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = ref.watch(isAndroidProvider) ? 'mobile' : 'desktop';
    // Also while on the other one, or there would be no way back.
    if (ref.watch(hasBothDevicesProvider).valueOrNull != true &&
        ref.watch(deviceProvider) == own) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(right: Space.s),
      child: Segmented<String>(
        options: const {'desktop': 'PC', 'mobile': 'Phone'},
        value: ref.watch(deviceProvider),
        onChanged: (v) => ref.read(deviceProvider.notifier).state = v,
      ),
    );
  }
}

class DayPicker extends ConsumerWidget {
  final DateTime day;
  final DateTime today;
  const DayPicker({super.key, required this.day, required this.today});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void go(DateTime to) => ref.read(selectedDayProvider.notifier).state =
        to.isBefore(today) ? to : null;
    final isToday = day == today;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Day before',
          icon: const Icon(AppIcons.back, size: 18),
          onPressed: () => go(DateTime(day.year, day.month, day.day - 1)),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: context.colors.ink,
            padding: const EdgeInsets.symmetric(horizontal: Space.s),
          ),
          onPressed: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: day,
              firstDate: DateTime(2020),
              lastDate: today,
            );
            if (picked != null) go(picked);
          },
          child: Text(MaterialLocalizations.of(context).formatShortDate(day)),
        ),
        IconButton(
          tooltip: 'Day after',
          icon: const Icon(AppIcons.forward, size: 18),
          onPressed: isToday
              ? null
              : () => go(DateTime(day.year, day.month, day.day + 1)),
        ),
      ],
    );
  }
}

class _Day extends ConsumerWidget {
  final DayUsage usage;
  final DateTime day;
  final bool isToday;
  const _Day({required this.usage, required this.day, required this.isToday});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // On a PC the phone is in the sidebar.
    final pc =
        isToday &&
            ref.watch(isAndroidProvider) &&
            ref.watch(deviceProvider) == 'mobile' &&
            (ref.watch(otherDeviceProvider)?.live ?? false)
        ? OtherLiveCard(
            color: context.colors.surface,
            radius: Corner.card,
            padding: const EdgeInsets.all(Space.card),
          )
        : null;
    final hero = _ScreenTime(usage: usage, day: day, isToday: isToday);
    final goals = _Goals(usage: usage, day: day);
    final tiles = _Tiles(day: day, isToday: isToday);
    final week = _Week(day: day);
    final apps = usage.isEmpty ? null : _AppList(usage: usage);
    final groups = usage.isEmpty ? null : _Groups(usage: usage);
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
          ? stack([hero, pc, tiles, goals, week, apps, groups])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: stack([hero, pc, apps])),
                const SizedBox(width: Space.m),
                SizedBox(
                  width: 372,
                  child: stack([goals, tiles, week, groups]),
                ),
              ],
            ),
    );
  }
}

/// The day's goals as rings, each named next to them.
class _Goals extends ConsumerWidget {
  final DayUsage usage;
  final DateTime day;
  const _Goals({required this.usage, required this.day});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final health = ref.watch(healthProvider(day)).valueOrNull;
    final decimal = MaterialLocalizations.of(context).formatDecimal;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final limit = settings.screenLimitMs;
    final sleep = settings.sleepGoal * 60000;
    final steps = health?.data?.steps ?? 0;
    final asleep = health?.night?.asleepMs ?? 0;
    final phone = ref.watch(deviceProvider) == 'mobile';
    final goals = [
      if (limit > 0)
        (
          dark ? const Color(0xFF6E92FF) : TileTone.time.from,
          usage.totalMs / limit,
          formatDuration(usage.totalMs),
          'of ${formatDuration(limit)} on your ${phone ? 'phone' : 'PC'}',
        ),
      if (settings.stepGoal > 0 && health?.data != null)
        (
          dark ? const Color(0xFF7FD96C) : TileTone.move.from,
          steps / settings.stepGoal,
          decimal(steps),
          'of ${decimal(settings.stepGoal)} steps',
        ),
      if (sleep > 0 && asleep > 0)
        (
          dark ? const Color(0xFFB39DFF) : TileTone.sleep.from,
          asleep / sleep,
          formatDuration(asleep),
          'of ${formatDuration(sleep)} sleep',
        ),
    ];
    if (goals.isEmpty) return const SizedBox.shrink();
    return Panel(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('Goals'),
                const SizedBox(height: Space.m),
                for (final (color, _, value, of) in goals)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          margin: const EdgeInsets.only(top: 8, right: 10),
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(value, style: context.text.figure),
                              Text(of, style: context.text.caption),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: Space.m),
          GoalRings([for (final (color, part, _, _) in goals) (color, part)]),
        ],
      ),
    );
  }
}

/// Sleep, steps, breaks and blocking at a glance.
class _Tiles extends ConsumerWidget {
  final DateTime day;
  final bool isToday;
  const _Tiles({required this.day, required this.isToday});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(healthProvider(day)).valueOrNull;
    final blocker = ref.watch(blockerProvider);
    final android = ref.watch(isAndroidProvider);
    void go(AppTab tab) => ref.read(tabProvider.notifier).state = tab;
    void open(Topic t) => ref.read(topicProvider.notifier).state = t;

    final night = health?.night;
    final data = health?.data;
    final walks = health?.walks ?? const [];
    final pickups = health?.pickups ?? 0;
    // On a PC these need a phone; until then, say so once.
    final hasPhone = android || !(health?.isEmpty ?? true);
    final rules = blocker.rules.length;
    final tiles = [
      if (hasPhone) ...[
        StatTile(
          tone: TileTone.sleep,
          art: ArtKind.moon,
          title: 'Sleep',
          value: night == null ? null : formatDuration(night.asleepMs),
          note: night == null
              ? 'Shows after your next night'
              : '${formatTime(context, night.start)} to '
                    '${formatTime(context, night.end)}',
          onTap: () => open(Topic.sleep),
        ),
        StatTile(
          tone: TileTone.move,
          art: ArtKind.steps,
          title: 'Steps',
          value: data == null
              ? null
              : MaterialLocalizations.of(context).formatDecimal(data.steps),
          note: data == null
              ? 'Turn on Health Connect to count them'
              : walks.isEmpty
              ? 'No longer walks'
              : '${walks.length} ${walks.length == 1 ? 'walk' : 'walks'}, '
                    '${formatDuration(walks.fold(0, (ms, w) => ms + w.length.inMilliseconds))}',
          onTap: () => open(Topic.steps),
        ),
        StatTile(
          tone: TileTone.rest,
          art: ArtKind.mug,
          title: 'Longest break',
          value: (health?.longestBreakMs ?? 0) == 0
              ? null
              : formatDuration(health!.longestBreakMs),
          note: pickups == 0
              ? 'Time away from your phone'
              : 'Picked up $pickups ${pickups == 1 ? 'time' : 'times'}',
          onTap: () => open(Topic.breaks),
        ),
      ] else
        StatTile(
          tone: TileTone.time,
          art: ArtKind.phone,
          title: 'Your phone',
          value: null,
          note: 'Connect it to see screen time, sleep and steps here',
          onTap: () => go(AppTab.settings),
        ),
      StatTile(
        tone: TileTone.guard,
        art: ArtKind.shield,
        title: 'Blocker',
        value: rules == 0 ? null : '$rules ${rules == 1 ? 'app' : 'apps'}',
        note: rules == 0
            ? 'Block what takes too much of your day'
            : blocker.isLocked
            ? 'Locked with a password'
            : 'Not locked',
        onTap: () => go(AppTab.blocker),
      ),
    ];
    return Column(
      children: [
        for (var i = 0; i < tiles.length; i += 2) ...[
          if (i > 0) const SizedBox(height: Space.m),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[i]),
                if (i + 1 < tiles.length) ...[
                  const SizedBox(width: Space.m),
                  Expanded(child: tiles[i + 1]),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// The day's number, how it compares, and the hours it fell in.
class _ScreenTime extends ConsumerWidget {
  final DayUsage usage;
  final DateTime day;
  final bool isToday;
  const _ScreenTime({
    required this.usage,
    required this.day,
    required this.isToday,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final limit = ref.watch(settingsProvider).screenLimitMs;
    final left = limit - usage.totalMs;
    final usual = ref.watch(usualProvider(day)).valueOrNull;

    String hour(int h) => formatMinute(context, h * 60);
    final groups = [
      for (final apps in usage.hours)
        {
          for (final g in UsageGroup.values)
            g: apps.entries
                .where(
                  (e) => AppCategoryExtension.fromAppName(e.key).group == g,
                )
                .fold(0, (sum, e) => sum + e.value),
        },
    ];

    final own = ref.watch(isAndroidProvider) ? 'mobile' : 'desktop';
    return ToneHeadCard(
      tone: TileTone.time,
      art: ArtKind.clock,
      head: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Screen time', style: OnTone.title(context)),
          Padding(
            padding: OnTone.besideArt,
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Space.m,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    formatDuration(usage.totalMs),
                    style: OnTone.big(context),
                  ),
                ),
                if (_percent(usage.totalMs, usual) case final percent?)
                  DeltaChip(
                    percent,
                    onTone: true,
                    meaning: _compare(usage.totalMs, usual, isToday),
                  ),
              ],
            ),
          ),
          Padding(
            padding: OnTone.besideArt,
            child: Text(
              usage.isEmpty
                  ? (isToday
                        ? 'Your day fills in here as you use your apps.'
                        : 'Nothing was recorded on this day.')
                  : _compare(usage.totalMs, usual, isToday),
              style: OnTone.body(context),
            ),
          ),
          if (limit > 0) ...[
            const SizedBox(height: Space.s),
            ProgressBar(
              value: usage.totalMs / limit,
              color: Colors.white,
              track: Colors.white.withValues(alpha: 0.24),
            ),
            const SizedBox(height: Space.xs),
            Text(
              left > 0
                  ? '${formatDuration(left)} left of your '
                        '${formatDuration(limit)} limit'
                  : left == 0
                  ? 'At your ${formatDuration(limit)} limit'
                  : '${formatDuration(-left)} over your '
                        '${formatDuration(limit)} limit',
              style: context.text.caption.copyWith(color: OnTone.soft),
            ),
          ],
          if (isToday && ref.watch(deviceProvider) != own) ...[
            const SizedBox(height: Space.s),
            const OtherLiveLine(onTone: true),
          ],
        ],
      ),
      children: [
        if (!usage.isEmpty)
          DayBars(
            height: 124,
            labels: [for (var h = 0; h < 24; h++) h % 6 == 0 ? hour(h) : ''],
            parts: [
              for (final g in groups)
                [for (final e in g.entries) (c.group(e.key), e.value)],
            ],
            hint: MediaQuery.sizeOf(context).width < Breakpoint.phone
                ? 'Tap an hour to see its apps'
                : 'Point at an hour to see its apps',
            describe: (h) =>
                _describeHour('${hour(h)} to ${hour(h + 1)}', usage.hours[h]),
          ),
      ],
    );
  }

  /// How far from usual, when that is far enough to mean anything.
  static int? _percent(int ms, int? usual) {
    if (usual == null || usual < 15 * 60000) return null;
    final percent = (100 * (ms - usual) / usual).round();
    return percent.abs() < 5 || (ms - usual).abs() < 5 * 60000 ? null : percent;
  }

  static String _compare(int ms, int? usual, bool isToday) {
    if (usual == null) {
      return 'After a few days, you can see how this compares.';
    }
    final by = isToday ? ' by now' : '';
    final difference = ms - usual;
    if (difference.abs() < max(5 * 60000, usual * 0.05)) {
      return 'About the same as usual$by';
    }
    return '${formatDuration(difference.abs())} '
        '${difference > 0 ? 'more' : 'less'} than usual$by';
  }

  static String _describeHour(String hour, Map<String, int> apps) {
    if (apps.isEmpty) return '$hour: nothing';
    final top = apps.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      '$hour: ${formatDuration(apps.values.fold(0, (a, b) => a + b))}',
      for (final e in top.take(3)) '${e.key} ${formatDuration(e.value)}',
    ].join('  ·  ');
  }
}

/// The days around this one, to compare and to jump to.
class _Week extends ConsumerWidget {
  final DateTime day;
  const _Week({required this.day});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dayOf(ref.watch(clockProvider)());
    return Panel(
      child: Loaded(
        ref.watch(weekProvider(day)),
        builder: (week) {
          final used = [
            for (final (_, ms) in week)
              if (ms > 0) ms,
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle(
                week.last.$1 == today ? 'Last 7 days' : 'That week',
                trailing: used.isEmpty
                    ? null
                    : Text(
                        '${formatDuration(used.fold(0, (a, b) => a + b) ~/ used.length)} a day',
                        style: context.text.caption,
                      ),
              ),
              const SizedBox(height: Space.m),
              PillBars(
                labels: [for (final (d, _) in week) weekdayShort(d)],
                values: [for (final (_, ms) in week) ms],
                selected: week.indexWhere((w) => w.$1 == day),
                describe: (i) =>
                    '${weekdayName(week[i].$1)}: '
                    '${week[i].$2 == 0 ? 'nothing' : formatDuration(week[i].$2)}',
                onTap: (i) => ref.read(selectedDayProvider.notifier).state =
                    week[i].$1 == today ? null : week[i].$1,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// How the day splits between kinds of apps.
class _Groups extends StatelessWidget {
  final DayUsage usage;
  const _Groups({required this.usage});

  @override
  Widget build(BuildContext context) {
    final used = [
      for (final g in UsageGroup.values)
        if (usage.groups[g]! > 0) g,
    ];
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Categories'),
          const SizedBox(height: Space.m),
          Center(
            child: Donut(
              parts: [
                for (final g in used)
                  (context.colors.group(g), usage.groups[g]!),
              ],
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatDuration(usage.totalMs),
                    style: context.text.figure,
                  ),
                  Text(
                    '${usage.apps.length} '
                    '${usage.apps.length == 1 ? 'app' : 'apps'}',
                    style: context.text.caption,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.m),
          for (final g in used)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  GroupMark(g),
                  const SizedBox(width: Space.s),
                  Expanded(child: Text(g.label, style: context.text.body)),
                  Text(
                    formatDuration(usage.groups[g]!),
                    style: context.text.duration,
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '${(100 * usage.groups[g]! / usage.totalMs).round()}%',
                      textAlign: TextAlign.right,
                      style: context.text.caption,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _AppList extends StatefulWidget {
  final DayUsage usage;
  const _AppList({required this.usage});

  @override
  State<_AppList> createState() => _AppListState();
}

class _AppListState extends State<_AppList> {
  static const _short = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final apps = widget.usage.apps;
    // Three make a podium; fewer are just a list.
    final top = apps.length < 3 ? const <AppTotal>[] : apps.take(3).toList();
    final rest = apps.skip(top.length);
    final shown = _all ? rest : rest.take(_short);
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: Space.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.card),
            child: SectionTitle(
              'Most used',
              trailing: Text(
                '${apps.length} ${apps.length == 1 ? 'app' : 'apps'}, '
                '${widget.usage.switches} '
                '${widget.usage.switches == 1 ? 'switch' : 'switches'}',
                style: context.text.caption,
              ),
            ),
          ),
          const SizedBox(height: Space.m),
          if (top.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.s),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, app) in top.indexed) ...[
                      if (i > 0) const SizedBox(width: Space.s),
                      Expanded(
                        child: _TopApp(
                          app,
                          share: app.ms / widget.usage.totalMs,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          for (final app in shown)
            AppRow(
              app: app,
              share: app.ms / apps.first.ms,
              onTap: () => showAppDetails(context, app.name),
            ),
          if (rest.length > _short)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.m, Space.xs, 0, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _all = !_all),
                  child: Text(
                    _all ? 'Show fewer' : 'Show all ${apps.length} apps',
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One of the day's three leading apps, on its category's colour.
class _TopApp extends StatelessWidget {
  final AppTotal app;
  final double share;
  const _TopApp(this.app, {required this.share});

  @override
  Widget build(BuildContext context) {
    final color = context.colors.group(app.category.group);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Color.alphaBlend(
        color.withValues(alpha: dark ? 0.2 : 0.1),
        context.colors.surface,
      ),
      borderRadius: const BorderRadius.all(Radius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showAppDetails(context, app.name),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.s, Space.l, Space.s, 14),
          child: Column(
            children: [
              AppIcon(app.name, size: 48),
              const SizedBox(height: 10),
              Text(
                app.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.caption.copyWith(
                  color: context.colors.inkMuted,
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(formatDuration(app.ms), style: context.text.figure),
              ),
              const SizedBox(height: Space.s),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.s),
                child: ProgressBar(
                  value: share,
                  color: color,
                  track: color.withValues(alpha: 0.2),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${(100 * share).round()}% of the day',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.caption.copyWith(
                  fontSize: 11.5,
                  color: context.colors.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
