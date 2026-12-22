import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/day_bars.dart';
import 'package:focustrack/app/app_row.dart';
import 'package:focustrack/app/format.dart';
import 'package:focustrack/app/phone_tracking.dart';
import 'package:focustrack/app/today_screen.dart';
import 'package:focustrack/design/art.dart';
import 'package:focustrack/design/charts.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/tiles.dart';
import 'package:focustrack/design/icons.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/models/usage_group.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/usage_summary.dart';

class TrendsScreen extends ConsumerWidget {
  const TrendsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(periodDaysProvider);
    final usage = ref.watch(periodUsageProvider(count));
    return ScreenBody(
      title: 'Trends',
      trailing: const Wrap(
        runSpacing: Space.s,
        children: [DeviceSwitch(), PeriodSwitch()],
      ),
      onRefresh: ref.watch(isAndroidProvider)
          ? () async {
              await syncPhone(ref);
              ref.invalidate(periodUsageProvider);
            }
          : null,
      children: [
        const PhoneAccessNotice(),
        Loaded(
          usage,
          onRetry: () => ref.invalidate(periodUsageProvider),
          builder: (data) => data.totalMs == 0
              ? const Panel(
                  child: EmptyState(
                    title: 'Nothing to compare yet',
                    message:
                        'Patterns show up here once FocusTrack has been '
                        'running for a day or two.',
                  ),
                )
              : _Period(data: data),
        ),
      ],
    );
  }
}

class PeriodSwitch extends ConsumerWidget {
  const PeriodSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Segmented<int>(
    options: const {7: '7 days', 28: '28 days'},
    value: ref.watch(periodDaysProvider),
    onChanged: (v) => ref.read(periodDaysProvider.notifier).state = v,
  );
}

class _Period extends ConsumerWidget {
  final PeriodUsage data;
  const _Period({required this.data});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busiest = data.days.reduce((a, b) => a.totalMs >= b.totalMs ? a : b);
    final lead = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: OnTone.besideArt.copyWith(bottom: Space.s),
          child: Text(
            'Average screen time a day',
            style: OnTone.title(context),
          ),
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.m,
          children: [
            Padding(
              padding: OnTone.besideArt,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatDuration(data.averageMs),
                  style: OnTone.big(context),
                ),
              ),
            ),
            if (_change(data) case final percent?)
              DeltaChip(percent, onTone: true, meaning: _comparison(data)),
          ],
        ),
        const SizedBox(height: Space.xs),
        Padding(
          padding: OnTone.besideArt,
          child: Text(_comparison(data), style: OnTone.body(context)),
        ),
      ],
    );
    final figures = [
      Figure('Total', formatDuration(data.totalMs)),
      Figure(
        'Longest day, ${weekdayShort(busiest.day)}',
        formatDuration(busiest.totalMs),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToneHeadCard(
          tone: TileTone.trend,
          art: ArtKind.chart,
          head: lead,
          children: [
            Row(children: [for (final f in figures) Expanded(child: f)]),
            const SizedBox(height: Space.xl),
            _Days(
              data: data,
              limitMs: ref.watch(settingsProvider).screenLimitMs,
            ),
          ],
        ),
        const SizedBox(height: Space.m),
        LayoutBuilder(
          builder: (context, box) {
            final changes = _Changes(data: data);
            final heat = _HeatPanel(
              heat: data.heat,
              // One late night isn't a habit.
              enoughDays: data.activeDays >= 3,
            );
            return box.maxWidth < 860
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      changes,
                      const SizedBox(height: Space.l),
                      heat,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: heat),
                      const SizedBox(width: Space.l),
                      SizedBox(width: 340, child: changes),
                    ],
                  );
          },
        ),
      ],
    );
  }
}

int? _change(PeriodUsage data) {
  if (data.previousTotalMs < 3600000) return null;
  final percent =
      (100 * (data.totalMs - data.previousTotalMs) / data.previousTotalMs)
          .round();
  return percent.abs() < 3 ? null : percent;
}

String _comparison(PeriodUsage data) {
  final count = data.days.length;
  // Under an hour, a difference would only be noise.
  if (data.previousTotalMs < 3600000) {
    return 'No earlier $count days to compare with yet';
  }
  final difference = data.totalMs - data.previousTotalMs;
  if (difference.abs() < data.previousTotalMs * 0.03) {
    return 'About the same as the $count days before';
  }
  return '${formatDuration(difference.abs())} '
      '${difference > 0 ? 'more' : 'less'} in total than the $count days before';
}

/// The apps whose time moved most since the stretch before.
class _Changes extends StatelessWidget {
  final PeriodUsage data;
  const _Changes({required this.data});

  @override
  Widget build(BuildContext context) {
    final count = data.days.length;
    final moved = data.previousTotalMs < 3600000
        ? const <AppChange>[]
        : [
            for (final a in data.changes)
              if ((a.ms - a.before).abs() >= 5 * 60000) a,
          ];
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            'What changed',
            hint: 'Compared with the $count days before',
          ),
          const SizedBox(height: Space.s),
          if (moved.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.s),
              child: Text(
                data.previousTotalMs < 3600000
                    ? 'Changes show here once there are earlier days to '
                          'compare with.'
                    : 'No app moved by more than a few minutes.',
                style: context.text.muted,
              ),
            ),
          for (final a in moved.take(6))
            AppLine(
              app: a.app,
              trailing: Row(
                children: [
                  Icon(
                    a.ms > a.before ? AppIcons.up : AppIcons.down,
                    size: 14,
                    color: context.colors.inkMuted,
                    semanticLabel: a.ms > a.before ? 'Up' : 'Down',
                  ),
                  const SizedBox(width: 2),
                  Text(
                    formatDuration((a.ms - a.before).abs()),
                    style: context.text.duration,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Days extends ConsumerStatefulWidget {
  final PeriodUsage data;
  final int limitMs;
  const _Days({required this.data, required this.limitMs});

  @override
  ConsumerState<_Days> createState() => _DaysState();
}

class _DaysState extends ConsumerState<_Days> {
  bool _table = false;

  void _open(DateTime day) {
    final isToday = day == dayOf(ref.read(clockProvider)());
    ref.read(selectedDayProvider.notifier).state = isToday ? null : day;
    ref.read(tabProvider.notifier).state = AppTab.today;
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final used = [
      for (final g in UsageGroup.values)
        if (data.days.any((d) => d.groups[g]! > 0)) g,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Day by day',
          trailing: TextButton(
            onPressed: () => setState(() => _table = !_table),
            child: Text(_table ? 'Show chart' : 'Show table'),
          ),
        ),
        const SizedBox(height: Space.s),
        if (_table)
          _table_(data, used)
        else ...[
          Wrap(
            spacing: Space.l,
            runSpacing: Space.xs,
            children: [
              for (final g in used)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GroupMark(g),
                    const SizedBox(width: 6),
                    Text(g.label, style: context.text.caption),
                  ],
                ),
              if (widget.limitMs > 0)
                Text(
                  '- - -  Your limit, ${formatDuration(widget.limitMs)}',
                  style: context.text.caption,
                ),
            ],
          ),
          const SizedBox(height: Space.m),
          DayBars(
            height: 220,
            labels: [
              for (final d in data.days)
                data.days.length <= 7
                    ? weekdayShort(d.day)
                    : '${d.day.day}/${d.day.month}',
            ],
            hint: MediaQuery.sizeOf(context).width < Breakpoint.phone
                ? 'Tap a day to read it, tap again to open it'
                : 'Point at a day to read it, click to open it',
            parts: [
              for (final d in data.days)
                [
                  for (final g in UsageGroup.values)
                    (context.colors.group(g), d.groups[g]!),
                ],
            ],
            targetMs: widget.limitMs,
            onTap: (i) => _open(data.days[i].day),
            describe: (i) {
              final d = data.days[i];
              return [
                '${_dayLabel(d.day)}: ${formatDuration(d.totalMs)}',
                for (final g in used)
                  if (d.groups[g]! > 0)
                    '${g.label} ${formatDuration(d.groups[g]!)}',
              ].join('  ·  ');
            },
          ),
        ],
      ],
    );
  }

  String _dayLabel(DateTime d) =>
      '${weekdayShort(d)} '
      '${MaterialLocalizations.of(context).formatShortMonthDay(d)}';

  Widget _table_(PeriodUsage data, List<UsageGroup> used) {
    final style = context.text.duration.copyWith(fontWeight: FontWeight.w400);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 36,
        dataRowMinHeight: 36,
        dataRowMaxHeight: 40,
        columnSpacing: Space.xl,
        horizontalMargin: 0,
        showCheckboxColumn: false,
        headingTextStyle: context.text.caption,
        columns: [
          const DataColumn(label: Text('Day')),
          for (final g in used) DataColumn(label: Text(g.label), numeric: true),
          const DataColumn(label: Text('Total'), numeric: true),
        ],
        rows: [
          for (final d in data.days.reversed)
            DataRow(
              onSelectChanged: (_) => _open(d.day),
              cells: [
                DataCell(Text(_dayLabel(d.day), style: context.text.body)),
                for (final g in used)
                  DataCell(Text(formatDuration(d.groups[g]!), style: style)),
                DataCell(
                  Text(formatDuration(d.totalMs), style: context.text.duration),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Which hours of the week the time falls in.
class _HeatPanel extends StatefulWidget {
  final List<List<int>> heat;
  final bool enoughDays;
  const _HeatPanel({required this.heat, required this.enoughDays});

  @override
  State<_HeatPanel> createState() => _HeatPanelState();
}

class _HeatPanelState extends State<_HeatPanel> {
  (int, int)? _cell;

  String _hour(int h) => formatMinute(context, h * 60);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final heat = widget.heat;
    final peak = heat.expand((r) => r).reduce(max);
    final best = widget.enoughDays ? PeriodUsage.peakHour(heat) : null;
    const labelWidth = 40.0, rowHeight = 22.0;

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            'When you are on screen',
            hint: best == null
                ? 'Your busiest hours show here after a few days.'
                : 'Most of all between ${_hour(best)} and ${_hour(best + 2)}',
          ),
          const SizedBox(height: Space.m),
          LayoutBuilder(
            builder: (context, box) {
              final cell = (box.maxWidth - labelWidth) / 24;
              void read(Offset p) {
                final h = ((p.dx - labelWidth) / cell).floor();
                final w = (p.dy / rowHeight).floor();
                final next = h < 0 || h > 23 || w < 0 || w > 6 ? null : (w, h);
                if (next != _cell) setState(() => _cell = next);
              }

              return MouseRegion(
                onHover: (e) => read(e.localPosition),
                onExit: (_) => setState(() => _cell = null),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (e) => read(e.localPosition),
                  onHorizontalDragUpdate: (e) => read(e.localPosition),
                  child: Column(
                    children: [
                      for (var w = 0; w < 7; w++)
                        SizedBox(
                          height: rowHeight,
                          child: Row(
                            children: [
                              SizedBox(
                                width: labelWidth,
                                child: Text(
                                  weekdayShort(DateTime(2024, 1, 1 + w)),
                                  style: context.text.caption,
                                ),
                              ),
                              for (var h = 0; h < 24; h++)
                                Expanded(
                                  child: Container(
                                    margin: const EdgeInsets.all(1),
                                    decoration: BoxDecoration(
                                      color: heat[w][h] == 0
                                          ? c.raised
                                          : Color.lerp(
                                              c.accentWash,
                                              c.accent,
                                              0.15 + 0.85 * heat[w][h] / peak,
                                            ),
                                      borderRadius: const BorderRadius.all(
                                        Corner.mark,
                                      ),
                                      border: _cell == (w, h)
                                          ? Border.all(color: c.ink, width: 1.5)
                                          : null,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      const SizedBox(height: Space.xs),
                      Row(
                        children: [
                          const SizedBox(width: labelWidth),
                          for (final h in [0, 6, 12, 18])
                            Expanded(
                              child: Text(
                                _hour(h),
                                style: context.text.caption,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: Space.xs),
          Text(
            _cell == null
                ? 'Stronger colour means more time on average'
                : '${weekdayName(DateTime(2024, 1, 1 + _cell!.$1))} '
                      '${_hour(_cell!.$2)} – ${_hour(_cell!.$2 + 1)}  ·  '
                      '${formatDuration(heat[_cell!.$1][_cell!.$2])} on average',
            style: context.text.caption,
          ),
        ],
      ),
    );
  }
}
