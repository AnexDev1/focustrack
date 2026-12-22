import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/app_icon.dart';
import 'package:focustrack/app/blocker_flows.dart';
import 'package:focustrack/app/format.dart';
import 'package:focustrack/app/phone_protection.dart';
import 'package:focustrack/design/art.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/icons.dart';
import 'package:focustrack/design/tiles.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/models/block_rule.dart';
import 'package:focustrack/providers/blocker_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/usage_summary.dart';

class BlockerScreen extends ConsumerStatefulWidget {
  const BlockerScreen({super.key});

  @override
  ConsumerState<BlockerScreen> createState() => _BlockerScreenState();
}

class _BlockerScreenState extends ConsumerState<BlockerScreen> {
  // Rules start and end with the clock, not with new data.
  late final Timer _minute = Timer.periodic(
    const Duration(seconds: 20),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _minute;
  }

  @override
  void dispose() {
    _minute.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final blocker = ref.watch(blockerProvider);
    final android = ref.watch(isAndroidProvider);
    return ScreenBody(
      title: 'Blocker',
      maxWidth: 860,
      trailing: blocker.rules.isEmpty
          ? null
          : FilledButton.icon(
              onPressed: () => showBlockApps(context),
              icon: const Icon(AppIcons.add, size: 20),
              label: const Text('Block apps'),
            ),
      children: [
        _LockPanel(blocker),
        const SizedBox(height: Space.m),
        if (blocker.rules.isNotEmpty) ...[
          Builder(
            builder: (context) {
              final now = ref.watch(clockProvider)();
              final used = ref.watch(ownTodayProvider).valueOrNull ?? const {};
              int count(bool Function(BlockRule) test) =>
                  blocker.rules.where(test).length;
              return Facts(TileTone.guard, [
                (
                  AppIcons.locked,
                  'Blocked now',
                  '${count((r) => ruleStatus(context, blocker, r, now, used[r.name.trim().toLowerCase()] ?? 0).blocked)}',
                ),
                (
                  AppIcons.timer,
                  'Daily limits',
                  '${count((r) => r.when == BlockWhen.limit)}',
                ),
                (
                  AppIcons.today,
                  'Set hours',
                  '${count((r) => r.when == BlockWhen.hours)}',
                ),
              ]);
            },
          ),
          const SizedBox(height: Space.l),
        ],
        if (android) const PhoneProtectionPanel(),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: Space.card),
          child: blocker.rules.isEmpty
              ? EmptyState(
                  title: 'Nothing is blocked yet',
                  message:
                      'Block an app completely, after a daily limit, or '
                      'during set hours.',
                  action: FilledButton(
                    onPressed: () => showBlockApps(context),
                    child: const Text('Block apps'),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, (title, rules)) in [
                      for (final when in BlockWhen.values)
                        if ([
                              for (final r in blocker.rules)
                                if (r.when == when) r,
                            ]
                            case final rules when rules.isNotEmpty)
                          (
                            switch (when) {
                              BlockWhen.always => 'Always blocked',
                              BlockWhen.limit => 'Daily limits',
                              BlockWhen.hours => 'Blocked at set hours',
                            },
                            rules,
                          ),
                    ].indexed) ...[
                      if (i > 0) const Divider(height: Space.xxl),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Space.card,
                          0,
                          Space.card,
                          4,
                        ),
                        child: SectionTitle(title),
                      ),
                      for (final rule in rules) RuleRow(rule),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _LockPanel extends ConsumerWidget {
  final BlockerState blocker;
  const _LockPanel(this.blocker);

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    if (!await askPassword(context, ref, to: 'remove the lock')) return;
    await ref.read(blockerProvider.notifier).removeLock(unlocked: true);
    if (context.mounted) showMessage(context, 'The lock is off');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locked = blocker.isLocked;
    final android = ref.watch(isAndroidProvider);
    // Uninstalling is stopped as part of locking, once there is a password.
    final ready =
        !android ||
        (ref.watch(phoneProtectionProvider).valueOrNull?.watching ?? false);

    final action = locked
        ? FilledButton(
            style: _onTone,
            onPressed: () => _remove(context, ref),
            child: const Text('Remove lock'),
          )
        : FilledButton(
            style: _onTone,
            onPressed: ready ? () => showLockSetup(context) : null,
            child: const Text('Lock with a friend'),
          );

    return TopicHero(
      tone: TileTone.guard,
      art: ArtKind.shield,
      value: !locked
          ? 'Not locked'
          : blocker.lock!.friend.isEmpty
          ? 'Locked by your friend'
          : 'Locked by ${blocker.lock!.friend}',
      note: locked
          ? 'Unblocking or loosening anything needs their password. '
                'You can still block more.'
          : ready
          ? 'You can undo any block yourself. To make it stick, have a '
                "friend set a password you don't know."
          : 'Turn on the protection below, then a friend can lock this '
                'with their password.',
      bottom: action,
    );
  }

  static final _onTone = FilledButton.styleFrom(
    backgroundColor: Colors.white,
    foregroundColor: TileTone.guard.to,
    disabledBackgroundColor: Colors.white.withValues(alpha: 0.2),
    disabledForegroundColor: Colors.white.withValues(alpha: 0.75),
  );
}

/// How a rule stands right now.
({String text, bool blocked}) ruleStatus(
  BuildContext context,
  BlockerState blocker,
  BlockRule rule,
  DateTime now,
  int usedMs,
) {
  if (blocker.isAllowed(rule.id, now)) {
    final until = blocker.allowed[rule.id]!;
    return (
      text: until.hour == 0 && until.minute == 0
          ? 'Open for the rest of today'
          : 'Open until ${formatTime(context, until)}',
      blocked: false,
    );
  }
  if (rule.blocks(now, usedMs)) return (text: 'Blocked', blocked: true);
  return (
    text: rule.when == BlockWhen.limit
        ? '${formatDuration(rule.limitMinutes * 60000 - usedMs)} left'
        : 'Open now',
    blocked: false,
  );
}

class RuleRow extends ConsumerWidget {
  final BlockRule rule;
  const RuleRow(this.rule, {super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final blocker = ref.watch(blockerProvider);
    final used =
        ref.watch(ownTodayProvider).valueOrNull?[rule.name
            .trim()
            .toLowerCase()] ??
        0;
    final status = ruleStatus(
      context,
      blocker,
      rule,
      ref.watch(clockProvider)(),
      used,
    );
    return InkWell(
      onTap: () => showRuleEditor(context, {rule.id: rule.name}),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.card, 10, Space.s, 10),
        child: Row(
          children: [
            AppIcon(rule.name, size: 36),
            const SizedBox(width: Space.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rule.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.body.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (rule.when != BlockWhen.always)
                    Text(
                      describeRule(context, rule),
                      style: context.text.caption,
                    ),
                  if (rule.when == BlockWhen.limit)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: ProgressBar(
                        value: used / (rule.limitMinutes * 60000),
                        color: status.blocked ? c.bad : c.accent,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: Space.s),
            if (status.blocked) ...[
              Icon(AppIcons.locked, size: 14, color: c.accentText),
              const SizedBox(width: Space.xs),
            ],
            Text(
              status.text,
              style: context.text.bodyStrong.copyWith(
                fontSize: 13,
                color: status.blocked ? c.accentText : c.inkMuted,
              ),
            ),
            if (status.blocked)
              IconButton(
                tooltip: 'Open ${rule.name} for a while',
                icon: const Icon(AppIcons.timer, size: 18),
                onPressed: () => allowForNow(context, ref, rule),
              )
            else
              const SizedBox(width: Space.m),
          ],
        ),
      ),
    );
  }
}

/// Covers the PC app after a blocked app was put away.
class BlockNotice extends ConsumerWidget {
  final BlockRule rule;
  final VoidCallback onDone;
  const BlockNotice({super.key, required this.rule, required this.onDone});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocker = ref.watch(blockerProvider);
    return Material(
      color: context.colors.canvas,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Space.xxl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(rule.name, size: 64),
                const SizedBox(height: Space.xl),
                Text(
                  '${rule.name} is blocked',
                  style: context.text.title.copyWith(fontSize: 32),
                ),
                const SizedBox(height: Space.s),
                Text(switch (rule.when) {
                  BlockWhen.always => 'You chose to block this app.',
                  BlockWhen.limit =>
                    "You've used your "
                        '${formatDuration(rule.limitMinutes * 60000)} for '
                        'today.',
                  BlockWhen.hours =>
                    'Blocked until ${formatMinute(context, rule.to)}.',
                }, style: context.text.muted.copyWith(fontSize: 16)),
                const SizedBox(height: Space.xxl),
                Wrap(
                  spacing: Space.s,
                  runSpacing: Space.s,
                  children: [
                    FilledButton(
                      autofocus: true,
                      onPressed: onDone,
                      child: const Text('OK'),
                    ),
                    TextButton(
                      onPressed: () async {
                        if (await allowForNow(context, ref, rule)) onDone();
                      },
                      child: Text(
                        blocker.isLocked
                            ? "Enter ${blocker.friend}'s password"
                            : 'Open it for a while',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
