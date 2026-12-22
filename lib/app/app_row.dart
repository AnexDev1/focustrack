import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/app_icon.dart';
import 'package:focustrack/app/blocker_flows.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/icons.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/models/block_rule.dart';
import 'package:focustrack/models/usage_group.dart';
import 'package:focustrack/providers/blocker_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/usage_summary.dart';

/// This app's rule id on this device, or null if it can't be blocked here,
/// such as a phone app looked at on the PC.
String? watchBlockId(WidgetRef ref, String app) {
  final own = ref.watch(isAndroidProvider) ? 'mobile' : 'desktop';
  if (ref.watch(deviceProvider) != own) return null;
  final apps = ref.watch(blockableAppsProvider).valueOrNull ?? const {};
  for (final e in apps.entries) {
    if (e.value == app) return e.key;
  }
  return null;
}

/// Finds an app's rule by the name its time is recorded under.
BlockRule? watchRule(WidgetRef ref, String app) {
  final id = watchBlockId(ref, app);
  return id == null
      ? null
      : ref.watch(blockerProvider.select((b) => b.ruleFor(id)));
}

/// An icon, a name and one thing at the end.
class AppLine extends StatelessWidget {
  final String app;
  final Widget trailing;
  const AppLine({super.key, required this.app, required this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        AppIcon(app, size: 24),
        const SizedBox(width: Space.m),
        Expanded(
          child: Text(
            app,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.body,
          ),
        ),
        const SizedBox(width: Space.s),
        trailing,
      ],
    ),
  );
}

/// An app with its time, as a bar against the busiest app in the list.
class AppRow extends ConsumerWidget {
  final AppTotal app;
  final double share;
  final VoidCallback onTap;
  const AppRow({
    super.key,
    required this.app,
    required this.share,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final group = app.category.group;
    final blockId = watchBlockId(ref, app.name);
    final rule = watchRule(ref, app.name);

    final name = Row(
      children: [
        Flexible(
          child: Text(
            app.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodyStrong,
          ),
        ),
        if (rule != null) ...[
          const SizedBox(width: 6),
          Icon(AppIcons.locked, size: 13, color: c.accentText),
        ],
      ],
    );
    final label = Text(
      switch (rule?.when) {
        // Days filled in from weekly totals have no single uses to count.
        null when app.sessions > 0 =>
          '${group.label}  ·  ${app.sessions} '
              '${app.sessions == 1 ? 'time' : 'times'}',
        null => group.label,
        BlockWhen.always => 'Always blocked',
        BlockWhen.limit => 'Limit: ${describeRule(context, rule!)}',
        BlockWhen.hours => 'Blocked ${describeRule(context, rule!)}',
      },
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: context.text.caption,
    );
    final time = Text(
      app.ms == 0 ? '–' : formatDuration(app.ms),
      textAlign: TextAlign.right,
      style: context.text.duration,
    );
    final bar = ProgressBar(value: share, color: c.group(group));

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.card,
          vertical: 10,
        ),
        child: Row(
          children: [
            AppIcon(app.name, size: 42),
            const SizedBox(width: Space.m),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => box.maxWidth < 480
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(child: name),
                              const SizedBox(width: Space.s),
                              time,
                            ],
                          ),
                          label,
                          const SizedBox(height: 7),
                          bar,
                        ],
                      )
                    : Row(
                        children: [
                          SizedBox(
                            width: 200,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [name, label],
                            ),
                          ),
                          const SizedBox(width: Space.l),
                          Expanded(child: bar),
                          SizedBox(width: 84, child: time),
                          SizedBox(
                            width: 48,
                            child: blockId == null
                                ? null
                                : IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: rule == null
                                        ? 'Block ${app.name}'
                                        : 'Change block',
                                    icon: Icon(
                                      rule == null
                                          ? AppIcons.block
                                          : AppIcons.edit,
                                      size: 18,
                                    ),
                                    onPressed: () => showRuleEditor(context, {
                                      blockId: app.name,
                                    }),
                                  ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
