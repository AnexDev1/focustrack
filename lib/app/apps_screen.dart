import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/app_details.dart';
import 'package:focustrack/app/app_row.dart';
import 'package:focustrack/app/phone_tracking.dart';
import 'package:focustrack/app/today_screen.dart';
import 'package:focustrack/app/trends_screen.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/icons.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/models/usage_group.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/usage_summary.dart';

class AppsScreen extends ConsumerStatefulWidget {
  const AppsScreen({super.key});

  @override
  ConsumerState<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends ConsumerState<AppsScreen> {
  String _search = '';
  UsageGroup? _group;

  @override
  Widget build(BuildContext context) {
    final count = ref.watch(periodDaysProvider);

    return ScreenBody(
      title: 'Apps',
      trailing: const Wrap(
        runSpacing: Space.s,
        children: [DeviceSwitch(), PeriodSwitch()],
      ),
      onRefresh: ref.watch(isAndroidProvider)
          ? () async {
              await syncPhone(ref);
              ref.invalidate(appTotalsProvider);
            }
          : null,
      children: [
        const PhoneAccessNotice(),
        TextField(
          onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
          decoration: const InputDecoration(
            hintText: 'Search apps',
            prefixIcon: Icon(AppIcons.search, size: 18),
          ),
        ),
        const SizedBox(height: Space.m),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Segmented<UsageGroup?>(
            options: {
              null: 'All',
              for (final g in UsageGroup.values) g: g.label,
            },
            value: _group,
            onChanged: (g) => setState(() => _group = g),
          ),
        ),
        const SizedBox(height: Space.l),
        Loaded(
          ref.watch(appTotalsProvider(count)),
          onRetry: () => ref.invalidate(appTotalsProvider),
          builder: (usage) {
            final all = usage.apps;
            final shown = [
              for (final a in all)
                if ((_search.isEmpty ||
                        a.name.toLowerCase().contains(_search)) &&
                    (_group == null || a.category.group == _group))
                  a,
            ];
            if (shown.isEmpty) {
              return Panel(
                child: EmptyState(
                  title: all.isEmpty ? 'No apps yet' : 'No matching apps',
                  message: all.isEmpty
                      ? 'Apps appear here once you have used them.'
                      : 'Try another name, or choose All.',
                ),
              );
            }
            final top = shown.first.ms;
            final list = Panel(
              padding: const EdgeInsets.symmetric(vertical: Space.s),
              child: Column(
                children: [
                  for (final a in shown)
                    AppRow(
                      app: a,
                      share: top == 0 ? 0 : a.ms / top,
                      onTap: () => showAppDetails(context, a.name),
                    ),
                ],
              ),
            );
            final since = usage.since;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${shown.length} ${shown.length == 1 ? 'app' : 'apps'}, '
                  '${formatDuration(shown.fold(0, (sum, a) => sum + a.ms))} '
                  'in the last $count days',
                  style: context.text.muted,
                ),
                if (since != null)
                  Text(
                    usage.filled
                        ? 'Days before ${MaterialLocalizations.of(context).formatShortMonthDay(since)} come from '
                              "Android's weekly totals."
                        : 'Recorded since ${MaterialLocalizations.of(context).formatShortMonthDay(since)}. Longer '
                              'periods show more as the days add up.',
                    style: context.text.caption,
                  ),
                const SizedBox(height: Space.m),
                list,
              ],
            );
          },
        ),
      ],
    );
  }
}
