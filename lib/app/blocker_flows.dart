import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/app_icon.dart';
import 'package:focustrack/app/format.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/icons.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/models/block_rule.dart';
import 'package:focustrack/providers/blocker_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/android_blocker.dart';
import 'package:focustrack/services/desktop_blocker.dart';
import 'package:focustrack/services/friend_lock.dart';
import 'package:focustrack/services/usage_summary.dart';
import 'package:focustrack/services/windows_desktop.dart';

/// Apps that can be blocked on this device: rule id -> name.
final blockableAppsProvider = FutureProvider.autoDispose<Map<String, String>>((
  ref,
) async {
  if (ref.watch(isAndroidProvider)) return ref.watch(phoneAppsProvider.future);
  final names = {
    ...ref.watch(appPathsProvider).keys,
    for (final a in (await ref.watch(appTotalsProvider(28).future)).apps)
      a.name,
  };
  return {
    for (final n in names)
      if (canBlockOnPc(n)) n.trim().toLowerCase(): n,
  };
});

/// "Always", "30m a day" or "10 PM to 7 AM, weekdays".
String describeRule(BuildContext context, BlockRule rule) =>
    switch (rule.when) {
      BlockWhen.always => 'Always',
      BlockWhen.limit => '${formatDuration(rule.limitMinutes * 60000)} a day',
      BlockWhen.hours =>
        '${formatMinute(context, rule.from)} to '
            '${formatMinute(context, rule.to)}, ${_days(rule.days)}',
    };

const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _days(Set<int> days) {
  if (days.length == 7) return 'every day';
  if (days.length == 5 && !days.contains(6) && !days.contains(7)) {
    return 'weekdays';
  }
  if (days.length == 2 && days.containsAll(const {6, 7})) return 'weekends';
  return [for (final d in days.toList()..sort()) _dayNames[d - 1]].join(', ');
}

/// Asks for the friend's password if a lock is on. True means go ahead.
Future<bool> askPassword(
  BuildContext context,
  WidgetRef ref, {
  required String to,
}) async {
  if (!ref.read(blockerProvider).isLocked) return true;
  return await showPanel<bool>(
        context,
        width: 400,
        builder: (_) => _PasswordPanel(to),
      ) ??
      false;
}

class _PasswordPanel extends ConsumerStatefulWidget {
  final String to;
  const _PasswordPanel(this.to);

  @override
  ConsumerState<_PasswordPanel> createState() => _PasswordPanelState();
}

class _PasswordPanelState extends ConsumerState<_PasswordPanel> {
  final _text = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || _text.text.isEmpty) return;
    setState(() => _busy = true);
    final result = await ref.read(blockerProvider.notifier).check(_text.text);
    if (!mounted) return;
    if (result == PasswordResult.correct) return Navigator.pop(context, true);
    final retryAt = ref.read(blockerProvider).retryAt;
    setState(() {
      _busy = false;
      _error = retryAt != null
          ? 'Too many tries. You can try again at '
                '${formatTime(context, retryAt.add(const Duration(seconds: 59)))}.'
          : "That isn't the password.";
      _text.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(blockerProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          lock.isLocked ? 'Ask ${lock.friend} to unlock' : 'Unlock',
          style: context.text.title.copyWith(fontSize: 20),
        ),
        const SizedBox(height: Space.xs),
        Text(
          'The password is needed to ${widget.to}.',
          style: context.text.muted,
        ),
        const SizedBox(height: Space.l),
        TextField(
          controller: _text,
          autofocus: true,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            hintText: 'Password',
            errorText: _error,
            errorMaxLines: 2,
          ),
        ),
        const SizedBox(height: Space.l),
        _Buttons(
          primary: _busy ? 'Checking' : 'Unlock',
          onPrimary: _busy ? null : _submit,
        ),
      ],
    );
  }
}

class _Buttons extends StatelessWidget {
  final String primary;
  final VoidCallback? onPrimary;
  final Widget? leading;
  const _Buttons({required this.primary, this.onPrimary, this.leading});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      ?leading,
      const Spacer(),
      TextButton(
        style: TextButton.styleFrom(foregroundColor: context.colors.inkMuted),
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      const SizedBox(width: Space.s),
      FilledButton(onPressed: onPrimary, child: Text(primary)),
    ],
  );
}

/// The friend's part: choosing the password.
Future<void> showLockSetup(BuildContext context) =>
    showPanel<void>(context, width: 440, builder: (_) => const _LockSetup());

class _LockSetup extends ConsumerStatefulWidget {
  const _LockSetup();

  @override
  ConsumerState<_LockSetup> createState() => _LockSetupState();
}

class _LockSetupState extends ConsumerState<_LockSetup> {
  final _name = TextEditingController();
  final _first = TextEditingController();
  final _second = TextEditingController();
  bool _handedOver = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final error = _first.text.length < FriendLock.minLength
        ? 'Use at least ${FriendLock.minLength} characters.'
        : _first.text != _second.text
        ? "The two passwords don't match."
        : null;
    if (error != null) return setState(() => _error = error);
    setState(() => _busy = true);
    final lock = await FriendLock.create(_first.text, friend: _name.text);
    if (!mounted) return;
    await ref.read(blockerProvider.notifier).setLock(lock);
    if (WindowsDesktop.available) WindowsDesktop.startsWithWindows = true;
    if (!mounted) return;
    Navigator.pop(context);
    showMessage(context, 'The lock is on');
    if (ref.read(isAndroidProvider)) {
      // Android asks for this itself; its page is one the lock would cover.
      await AndroidBlocker.allowSettings(1);
      await AndroidBlocker.requestAdmin();
    }
  }

  @override
  Widget build(BuildContext context) {
    final device = ref.watch(isAndroidProvider) ? 'phone' : 'PC';
    if (!_handedOver) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Have a friend set the password',
            style: context.text.title.copyWith(fontSize: 20),
          ),
          const SizedBox(height: Space.l),
          for (final (icon, text) in [
            (
              AppIcons.person,
              'Hand this $device to someone you trust. They choose a '
                  "password and don't tell you.",
            ),
            (
              AppIcons.lock,
              'After that, unblocking or loosening anything, or uninstalling '
                  'FocusTrack, needs their password. You can still block more.',
            ),
            (
              AppIcons.warning,
              "There is no reset. If your friend forgets it, FocusTrack can't "
                  'recover it, so ask them to write it down.',
            ),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: Space.l),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 20, color: context.colors.accentText),
                  const SizedBox(width: Space.m),
                  Expanded(child: Text(text, style: context.text.body)),
                ],
              ),
            ),
          const SizedBox(height: Space.s),
          _Buttons(
            primary: "I'm the friend",
            onPrimary: () => setState(() => _handedOver = true),
          ),
        ],
      );
    }
    InputDecoration field(String label) => InputDecoration(labelText: label);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Choose a password',
          style: context.text.title.copyWith(fontSize: 20),
        ),
        const SizedBox(height: Space.xs),
        Text(
          "Don't let the owner of this $device see it. Write it down somewhere "
          'only you can find.',
          style: context.text.muted,
        ),
        const SizedBox(height: Space.l),
        TextField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          maxLength: 24,
          decoration: field(
            'Your first name (optional)',
          ).copyWith(counterText: ''),
        ),
        const SizedBox(height: Space.m),
        for (final (controller, label) in [
          (_first, 'Password'),
          (_second, 'Password again'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: Space.m),
            child: TextField(
              controller: controller,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              onSubmitted: (_) => _save(),
              decoration: field(
                label,
              ).copyWith(errorText: controller == _second ? _error : null),
            ),
          ),
        const SizedBox(height: Space.xs),
        _Buttons(
          primary: _busy ? 'Locking' : 'Turn on the lock',
          onPrimary: _busy ? null : _save,
        ),
      ],
    );
  }
}

/// Picks apps, then when to block them.
Future<void> showBlockApps(BuildContext context) async {
  final apps = await showPanel<Map<String, String>>(
    context,
    padding: const EdgeInsets.fromLTRB(0, Space.xl, 0, Space.xl),
    builder: (_) => const _AppPicker(),
  );
  if (apps == null || apps.isEmpty || !context.mounted) return;
  await showRuleEditor(context, apps);
}

class _AppPicker extends ConsumerStatefulWidget {
  const _AppPicker();

  @override
  ConsumerState<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends ConsumerState<_AppPicker> {
  final _chosen = <String, String>{};
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final blocker = ref.watch(blockerProvider);
    final used = ref.watch(ownTodayProvider).valueOrNull ?? const {};
    int ms(String name) => used[name.trim().toLowerCase()] ?? 0;
    const side = EdgeInsets.symmetric(horizontal: Space.xl);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: side,
          child: Text(
            'Which apps?',
            style: context.text.title.copyWith(fontSize: 20),
          ),
        ),
        const SizedBox(height: Space.m),
        Padding(
          padding: side,
          child: TextField(
            onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
            decoration: const InputDecoration(
              hintText: 'Search apps',
              prefixIcon: Icon(AppIcons.search, size: 18),
            ),
          ),
        ),
        const SizedBox(height: Space.s),
        SizedBox(
          height: 340,
          child: Loaded(
            ref.watch(blockableAppsProvider),
            builder: (all) {
              final apps =
                  [
                    for (final e in all.entries)
                      if (blocker.ruleFor(e.key) == null &&
                          e.value.toLowerCase().contains(_search))
                        e,
                  ]..sort((a, b) {
                    final byTime = ms(b.value).compareTo(ms(a.value));
                    return byTime != 0
                        ? byTime
                        : a.value.toLowerCase().compareTo(
                            b.value.toLowerCase(),
                          );
                  });
              if (apps.isEmpty) {
                return EmptyState(
                  title: 'No apps found',
                  message: ref.read(isAndroidProvider)
                      ? 'Try another name.'
                      : 'Apps show up here once you have opened them on '
                            'this PC.',
                );
              }
              return Material(
                color: Colors.transparent,
                child: ListView.builder(
                  itemCount: apps.length,
                  itemBuilder: (context, i) {
                    final e = apps[i];
                    final on = _chosen.containsKey(e.key);
                    return Semantics(
                      checked: on,
                      child: InkWell(
                        onTap: () => setState(
                          () => on
                              ? _chosen.remove(e.key)
                              : _chosen[e.key] = e.value,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Space.xl,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              AppIcon(e.value, size: 28),
                              const SizedBox(width: Space.m),
                              Expanded(
                                child: Text(
                                  e.value,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.body,
                                ),
                              ),
                              if (ms(e.value) > 0)
                                Text(
                                  '${formatDuration(ms(e.value))} today',
                                  style: context.text.caption,
                                ),
                              const SizedBox(width: Space.m),
                              Icon(
                                on ? AppIcons.checkCircle : AppIcons.circle,
                                size: 22,
                                color: on
                                    ? context.colors.accentText
                                    : context.colors.inkFaint,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
        const SizedBox(height: Space.l),
        Padding(
          padding: side,
          child: _Buttons(
            primary: _chosen.length > 1 ? 'Next (${_chosen.length})' : 'Next',
            onPrimary: _chosen.isEmpty
                ? null
                : () => Navigator.pop(context, _chosen),
          ),
        ),
      ],
    );
  }
}

/// Chooses when [apps] (rule id -> name) are blocked. With one app that is
/// already blocked, it edits its rule.
Future<void> showRuleEditor(BuildContext context, Map<String, String> apps) =>
    showPanel<void>(context, builder: (_) => _RuleEditor(apps));

class _RuleEditor extends ConsumerStatefulWidget {
  final Map<String, String> apps;
  const _RuleEditor(this.apps);

  @override
  ConsumerState<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends ConsumerState<_RuleEditor> {
  late final BlockRule? _existing = widget.apps.length == 1
      ? ref.read(blockerProvider).ruleFor(widget.apps.keys.first)
      : null;
  late BlockWhen _when = _existing?.when ?? BlockWhen.always;
  late int _limit = _existing?.limitMinutes ?? 60;
  late int _from = _existing?.from ?? 22 * 60;
  late int _to = _existing?.to ?? 7 * 60;
  late Set<int> _days = _existing?.days ?? const {1, 2, 3, 4, 5, 6, 7};

  Future<void> _save() async {
    final rules = [
      for (final e in widget.apps.entries)
        BlockRule(
          id: e.key,
          name: e.value,
          when: _when,
          limitMinutes: _limit,
          from: _from,
          to: _to,
          days: _days,
        ),
    ];
    final notifier = ref.read(blockerProvider.notifier);
    final free = rules.every(notifier.isFree);
    if (!free && !await askPassword(context, ref, to: 'loosen this block')) {
      return;
    }
    await notifier.put(rules, unlocked: !free);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _remove() async {
    final rule = _existing!;
    if (!await askPassword(context, ref, to: 'unblock ${rule.name}')) return;
    await ref.read(blockerProvider.notifier).remove(rule.id, unlocked: true);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickTime(bool start) async {
    final now = start ? _from : _to;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now ~/ 60, minute: now % 60),
      helpText: start ? 'Blocked from' : 'Blocked until',
    );
    if (picked == null) return;
    final minute = picked.hour * 60 + picked.minute;
    setState(() => start ? _from = minute : _to = minute);
  }

  @override
  Widget build(BuildContext context) {
    final names = widget.apps.values.toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (final n in names.take(4))
              Padding(
                padding: const EdgeInsets.only(right: Space.s),
                child: AppIcon(n, size: 32),
              ),
            const SizedBox(width: Space.xs),
            Expanded(
              child: Text(
                names.length == 1 ? names.first : '${names.length} apps',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.title.copyWith(fontSize: 20),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.xl),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Segmented<BlockWhen>(
            options: const {
              BlockWhen.always: 'Always',
              BlockWhen.limit: 'Daily limit',
              BlockWhen.hours: 'Set hours',
            },
            value: _when,
            onChanged: (v) => setState(() => _when = v),
          ),
        ),
        const SizedBox(height: Space.l),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 132),
          child: switch (_when) {
            BlockWhen.always => Text(
              'Blocked all day, every day, until you change it here.',
              style: context.text.muted,
            ),
            BlockWhen.limit => _limitOptions(context),
            BlockWhen.hours => _hourOptions(context),
          },
        ),
        const SizedBox(height: Space.l),
        _Buttons(
          primary: _existing == null ? 'Block' : 'Save',
          onPrimary: _when == BlockWhen.hours && _days.isEmpty ? null : _save,
          leading: _existing == null
              ? null
              : TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: context.colors.bad,
                  ),
                  onPressed: _remove,
                  child: const Text('Unblock'),
                ),
        ),
      ],
    );
  }

  Widget _limitOptions(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Blocked for the rest of the day once you have used '
        '${widget.apps.length == 1 ? 'it' : 'each app'} for',
        style: context.text.muted,
      ),
      const SizedBox(height: Space.m),
      Wrap(
        spacing: Space.s,
        runSpacing: Space.s,
        children: [
          for (final m in {
            5,
            15,
            30,
            45,
            60,
            90,
            120,
            180,
            _limit,
          }.toList()..sort())
            _Pill(
              formatDuration(m * 60000),
              selected: m == _limit,
              onTap: () => setState(() => _limit = m),
            ),
        ],
      ),
    ],
  );

  Widget _hourOptions(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: Space.s,
        runSpacing: Space.s,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('Blocked from', style: context.text.muted),
          OutlinedButton(
            onPressed: () => _pickTime(true),
            child: Text(formatMinute(context, _from)),
          ),
          Text('to', style: context.text.muted),
          OutlinedButton(
            onPressed: () => _pickTime(false),
            child: Text(formatMinute(context, _to)),
          ),
          if (_to < _from)
            Text('the next morning', style: context.text.muted)
          else if (_to == _from)
            Text('all day', style: context.text.muted),
        ],
      ),
      const SizedBox(height: Space.l),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (var d = 1; d <= 7; d++)
            _Pill(
              _dayNames[d - 1],
              selected: _days.contains(d),
              onTap: () => setState(
                () => _days = _days.contains(d)
                    ? ({..._days}..remove(d))
                    : {..._days, d},
              ),
            ),
        ],
      ),
    ],
  );
}

class _Pill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Pill(this.label, {required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.accent : c.raised,
        borderRadius: Corner.control,
        child: InkWell(
          borderRadius: Corner.control,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Text(
              label,
              style: context.text.body.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: selected ? c.onAccent : c.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens a blocked app for a while, with the password if there is a lock.
Future<bool> allowForNow(
  BuildContext context,
  WidgetRef ref,
  BlockRule rule,
) async {
  if (!await askPassword(context, ref, to: 'open ${rule.name}')) return false;
  if (!context.mounted) return false;
  const restOfDay = 0;
  final minutes = await showChoice<int?>(
    context,
    title: 'Open ${rule.name} for',
    selected: null,
    options: const {
      15: '15 minutes',
      30: '30 minutes',
      60: '1 hour',
      restOfDay: 'The rest of today',
    },
  );
  if (minutes == null) return false;
  final now = ref.read(clockProvider)();
  await ref
      .read(blockerProvider.notifier)
      .allow(
        rule.id,
        minutes == restOfDay
            ? DateTime(now.year, now.month, now.day + 1)
            : now.add(Duration(minutes: minutes)),
        unlocked: true,
      );
  return true;
}
