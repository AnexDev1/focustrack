import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/app_icon.dart';
import 'package:focustrack/app/app_row.dart';
import 'package:focustrack/app/blocker_flows.dart';
import 'package:focustrack/app/day_bars.dart';
import 'package:focustrack/app/format.dart';
import 'package:focustrack/database/app_usage_database.dart';
import 'package:focustrack/design/charts.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/models/app_category.dart';
import 'package:focustrack/models/usage_group.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/session_math.dart';
import 'package:focustrack/services/usage_summary.dart';

/// Opens an app's details: a sheet on phones, a dialog on a PC.
void showAppDetails(BuildContext context, String app) =>
    showPanel<void>(context, width: 520, builder: (_) => AppDetails(app));

class AppDetails extends ConsumerStatefulWidget {
  final String app;
  const AppDetails(this.app, {super.key});

  @override
  ConsumerState<AppDetails> createState() => _AppDetailsState();
}

class _AppDetailsState extends ConsumerState<AppDetails> {
  /// The day looked at. Starts on the one chosen on Today.
  late DateTime _day =
      ref.read(selectedDayProvider) ?? dayOf(ref.read(clockProvider)());

  String get app => widget.app;

  @override
  Widget build(BuildContext context) {
    // Watched so a new category shows at once.
    ref.watch(settingsProvider.select((s) => s.categories));
    final category = AppCategoryExtension.fromAppName(app);
    final color = context.colors.group(category.group);
    final blockId = watchBlockId(ref, app);
    final rule = watchRule(ref, app);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            AppIcon(app, size: 52),
            const SizedBox(width: Space.l),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    app,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.title.copyWith(fontSize: 22),
                  ),
                  Text(category.displayName, style: context.text.caption),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.xl),
        Loaded(
          ref.watch(appHistoryProvider(app)),
          builder: (sessions) => _history(context, sessions, color),
        ),
        const SizedBox(height: Space.m),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              SettingRow(
                title: 'Category',
                detail: 'Counts as ${category.group.label}, past days included',
                trailing: Text(category.displayName, style: context.text.muted),
                onTap: () => _pickCategory(context, ref, category),
              ),
              if (blockId != null) ...[
                Divider(height: 1, thickness: 1, color: context.colors.line),
                SettingRow(
                  title: 'Block',
                  detail: rule == null
                      ? 'Always, after a daily limit, or during set hours'
                      : null,
                  trailing: Text(
                    rule == null ? 'Off' : describeRule(context, rule),
                    style: context.text.muted,
                  ),
                  onTap: () => showRuleEditor(context, {blockId: app}),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _history(
    BuildContext context,
    List<AppUsageSession> sessions,
    Color color,
  ) {
    final now = ref.read(clockProvider)();
    final days = [
      for (var i = appHistoryDays - 1; i >= 0; i--)
        DateTime(now.year, now.month, now.day - i),
    ];
    final byDay = <DateTime, int>{};
    final hours = List.filled(24, 0);
    for (final s in sessions) {
      s.msByDay.forEach((d, ms) => byDay[d] = (byDay[d] ?? 0) + ms);
      s.msByHour.forEach((hour, ms) {
        if (dayOf(hour) == _day) hours[hour.hour] += ms;
      });
    }
    // Every time it was open that day, the latest first.
    final uses = [
      for (final s in sessions)
        if (s.msByDay.containsKey(_day)) s,
    ]..sort((a, b) => b.startTime.compareTo(a.startTime));
    final long = [
      for (final s in uses)
        if (s.durationMs >= 60000) s,
    ];
    final total = byDay.values.fold(0, (a, b) => a + b);
    final usual = byDay.isEmpty ? 0 : total ~/ byDay.length;
    final ms = byDay[_day] ?? 0;
    // A day still going can't be compared with whole ones.
    final percent = _day == days.last || usual < 5 * 60000 || byDay.length < 3
        ? null
        : (100 * (ms - usual) / usual).round();
    final name = _day == days.last
        ? 'Today'
        : '${weekdayName(_day)}, '
              '${MaterialLocalizations.of(context).formatShortMonthDay(_day)}';
    String span(AppUsageSession s) =>
        '${formatTime(context, s.startTime)} to '
        '${formatTime(context, s.startTime.add(Duration(milliseconds: s.durationMs)))}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(name, style: context.text.muted),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.m,
          children: [
            Text(
              formatDuration(ms),
              style: context.text.display.copyWith(fontSize: 40),
            ),
            if (percent != null && percent.abs() >= 5)
              DeltaChip(percent, meaning: 'Compared with your usual day'),
          ],
        ),
        Text(
          uses.isEmpty
              ? 'Not used on this day.'
              : 'Opened ${uses.length} ${uses.length == 1 ? 'time' : 'times'}, '
                    'longest ${formatDuration(uses.fold(0, (a, s) => max(a, s.durationMs)))}',
          style: context.text.muted,
        ),
        const SizedBox(height: Space.xl),
        SectionTitle(
          'Last $appHistoryDays days',
          trailing: Text(
            'Usually ${formatDuration(usual)}',
            style: context.text.caption,
          ),
        ),
        const SizedBox(height: Space.m),
        PillBars(
          width: 16,
          color: color,
          labels: [for (final d in days) '${d.day}'],
          values: [for (final d in days) byDay[d] ?? 0],
          selected: days.indexOf(_day),
          describe: (i) =>
              '${weekdayName(days[i])} ${days[i].day}/${days[i].month}'
              '  ·  ${formatDuration(byDay[days[i]] ?? 0)}',
          onTap: (i) => setState(() => _day = days[i]),
        ),
        if (hours.any((ms) => ms > 0)) ...[
          const SizedBox(height: Space.xl),
          const SectionTitle('By hour'),
          const SizedBox(height: Space.s),
          DayBars(
            height: 120,
            labels: [
              for (var h = 0; h < 24; h++)
                h % 6 == 0 ? formatMinute(context, h * 60) : '',
            ],
            parts: [
              for (final ms in hours) [(color, ms)],
            ],
            describe: (h) =>
                '${formatMinute(context, h * 60)} to '
                '${formatMinute(context, h * 60 + 60)}  ·  '
                '${formatDuration(hours[h])}',
          ),
        ],
        if (uses.isNotEmpty) ...[
          const SizedBox(height: Space.l),
          const SectionTitle('Each time you opened it'),
          const SizedBox(height: Space.xs),
          for (final s in long.take(6))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 20,
                    margin: const EdgeInsets.only(right: Space.m),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: const BorderRadius.all(Radius.circular(2)),
                    ),
                  ),
                  Expanded(child: Text(span(s), style: context.text.body)),
                  Text(
                    formatDuration(s.durationMs),
                    style: context.text.duration,
                  ),
                ],
              ),
            ),
          if (uses.length > min(6, long.length))
            Text(
              '${long.isEmpty ? '' : 'And '}'
              '${uses.length - min(6, long.length)} '
              '${long.length > 6 ? 'more' : 'under a minute'}',
              style: context.text.caption,
            ),
        ],
      ],
    );
  }

  Future<void> _pickCategory(
    BuildContext context,
    WidgetRef ref,
    AppCategory current,
  ) async {
    final chosenByUser = ref
        .read(settingsProvider)
        .categories
        .containsKey(app.trim().toLowerCase());
    const automatic = 'automatic';
    final picked = await showChoice<String>(
      context,
      title: 'What is $app for?',
      selected: current.name,
      options: {
        for (final c in AppCategory.values)
          c.name: c.displayName == c.group.label
              ? c.displayName
              : '${c.displayName}  ·  ${c.group.label}',
        if (chosenByUser) automatic: 'Choose for me',
      },
    );
    if (picked == null) return;
    ref
        .read(settingsProvider.notifier)
        .setCategory(
          app,
          picked == automatic ? null : AppCategory.values.byName(picked),
        );
  }
}
