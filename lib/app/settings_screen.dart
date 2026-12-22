import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/blocker_flows.dart';
import 'package:focustrack/app/format.dart';
import 'package:focustrack/app/health_screen.dart';
import 'package:focustrack/app/phone_live.dart';
import 'package:focustrack/app/phone_settings.dart';
import 'package:focustrack/app/shell.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/icons.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/providers/app_usage_provider.dart';
import 'package:focustrack/providers/database_provider.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/android_health.dart';
import 'package:focustrack/services/app_usage_service.dart';
import 'package:focustrack/services/data_transfer_service.dart';
import 'package:focustrack/services/mobile_usage_sync.dart';
import 'package:focustrack/services/sync_controller.dart';
import 'package:focustrack/services/usage_summary.dart';
import 'package:focustrack/services/windows_desktop.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final android = ref.watch(isAndroidProvider);
    return ScreenBody(
      title: 'Settings',
      maxWidth: 680,
      children: [
        if (android) ...const [PhoneAccessSettings(), _HealthSettings()],
        const _Limit(),
        const _Appearance(),
        if (android) ...const [
          PhoneAlertSettings(),
          PhoneSyncSettings(),
        ] else ...const [_Recording(), PcPhoneSettings()],
        const _Data(),
        Text(
          'FocusTrack keeps everything on your own devices. '
          'There is no account and no cloud.',
          style: context.text.caption,
        ),
      ],
    );
  }
}

class _HealthSettings extends ConsumerWidget {
  const _HealthSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingGroup(
    title: 'Health',
    children: [
      SettingRow(
        title: 'Steps, sleep and heart rate',
        detail:
            'From Health Connect, which Samsung Health can share with. Tap to '
            'change what FocusTrack reads.',
        trailing: Text(switch (ref.watch(healthAccessProvider).valueOrNull) {
          HealthAccess.ready => 'On',
          HealthAccess.missing => 'Not installed',
          _ => 'Off',
        }, style: context.text.muted),
        onTap: () => requestHealth(context),
      ),
    ],
  );
}

class _Limit extends StatelessWidget {
  const _Limit();

  @override
  Widget build(BuildContext context) =>
      const SettingGroup(title: 'Screen time', children: [DailyLimitRow()]);
}

/// Also used in onboarding.
class DailyLimitRow extends ConsumerWidget {
  const DailyLimitRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(settingsProvider).screenLimit;
    return SettingRow(
      title: 'Daily limit',
      detail:
          'You hear about it 15 minutes before and when you reach it. To stop '
          'an app, use Blocker.',
      trailing: Text(
        current == 0 ? 'Off' : formatDuration(current * 60000),
        style: context.text.muted,
      ),
      onTap: () async {
        final picked = await showChoice<int>(
          context,
          title: 'Daily screen time limit',
          selected: current,
          options: {
            0: 'No limit',
            for (final m in {
              for (final h in const [1, 2, 3, 4, 5, 6, 8, 10]) h * 60,
              if (current > 0) current,
            }.toList()..sort())
              m: formatDuration(m * 60000),
          },
        );
        if (picked != null) {
          ref.read(settingsProvider.notifier).setScreenLimit(picked);
        }
      },
    );
  }
}

class _Appearance extends ConsumerWidget {
  const _Appearance();

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingGroup(
    title: 'Appearance',
    children: [
      SettingRow(
        title: 'Theme',
        trailing: Segmented<ThemeMode>(
          options: const {
            ThemeMode.system: 'System',
            ThemeMode.light: 'Light',
            ThemeMode.dark: 'Dark',
          },
          value: ref.watch(settingsProvider.select((s) => s.theme)),
          onChanged: ref.read(settingsProvider.notifier).setTheme,
        ),
      ),
    ],
  );
}

class _Recording extends ConsumerStatefulWidget {
  const _Recording();

  @override
  ConsumerState<_Recording> createState() => _RecordingState();
}

class _RecordingState extends ConsumerState<_Recording> {
  late bool _starts = WindowsDesktop.startsWithWindows;

  Future<void> _setStarts(bool on) async {
    if (!on &&
        !await askPassword(
          context,
          ref,
          to: 'stop FocusTrack starting with Windows',
        )) {
      return;
    }
    WindowsDesktop.startsWithWindows = on;
    if (mounted) setState(() => _starts = on);
  }

  @override
  Widget build(BuildContext context) => SettingGroup(
    title: 'This PC',
    children: [
      SettingRow(
        title: 'Start with Windows',
        detail:
            'Runs quietly near the clock, so recording and blocking are '
            'always on.',
        trailing: Switch(value: _starts, onChanged: _setStarts),
      ),
      SettingRow(
        title: 'Record app usage',
        detail:
            'Stops counting after 3 minutes without input, unless the app '
            'in front is playing sound. Locked and asleep never count.',
        trailing: Switch(
          value: !ref.watch(trackingPausedProvider),
          onChanged: (on) => setTrackingPaused(context, ref, !on),
        ),
      ),
    ],
  );
}

/// Pairs a phone with this PC.
class PcPhoneSettings extends ConsumerWidget {
  const PcPhoneSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final sync = ref.watch(phoneSyncProvider);
    final controller = ref.read(phoneSyncProvider.notifier);
    final phone = sync.phone;
    return SettingGroup(
      title: 'Phone',
      children: [
        SettingRow(
          title: 'Connect my phone',
          detail:
              sync.error ??
              'Each shows the other live, encrypted over your own network. '
                  'It connects again by itself whenever the two can meet.',
          trailing: Switch(
            value: sync.running,
            onChanged: (on) => on ? controller.start() : controller.stop(),
          ),
        ),
        if (sync.running)
          SettingRow(
            title: phone != null
                ? '${phone.device} is connected'
                : 'Waiting for your phone',
            detail: phone != null
                ? 'Live'
                : sync.lastSeen == null
                ? 'If Windows asks, allow FocusTrack on private networks.'
                : '${sync.lastDevice ?? 'Your phone'} was last here '
                      '${ago(context, sync.lastSeen!, DateTime.now())}.',
            trailing: phone == null ? null : const LiveDot(),
          ),
        if (sync.code != null)
          SettingRow(
            title: 'Code',
            detail:
                'Type it on your phone, in FocusTrack under Settings.'
                '${sync.addresses.isEmpty ? '' : ' If the phone asks for an address, use ${sync.addresses.join(' or ')}.'}',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SelectableText(
                  sync.code!,
                  style: context.text.figure.copyWith(letterSpacing: 1.5),
                ),
                const SizedBox(width: Space.xs),
                IconButton(
                  tooltip: 'Make a new code',
                  icon: Icon(AppIcons.refresh, size: 18, color: c.inkMuted),
                  onPressed: () async {
                    await controller.newCode();
                    if (context.mounted) {
                      showMessage(
                        context,
                        'New code made. Type it on your phone to connect again.',
                      );
                    }
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Data extends ConsumerWidget {
  const _Data();

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final db = await ref.read(databaseInitializerProvider.future);
    final sessions = await db.getAllSessions();
    if (sessions.isEmpty) {
      if (context.mounted) showMessage(context, 'There is nothing to export');
      return;
    }
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final path = await DataTransferService.pickSavePath(
      suggestedName: 'focustrack_$today.csv',
      extension: 'csv',
      dialogTitle: 'Export activity',
    );
    if (path == null) return;
    await DataTransferService.exportSessionsCsv(sessions, outputPath: path);
    if (context.mounted) {
      showMessage(context, 'Exported ${sessions.length} sessions');
    }
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final path = await DataTransferService.pickImportPath(
      dialogTitle: 'Import activity',
    );
    if (path == null) return;
    final db = await ref.read(databaseInitializerProvider.future);
    final count = await DataTransferService.importSessionsFromFile(db, path);
    ref.read(usageRevisionProvider.notifier).state++;
    if (context.mounted) {
      showMessage(
        context,
        count > 0
            ? 'Imported $count sessions'
            : 'Everything in that file is already here',
      );
    }
  }

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final android = ref.read(isAndroidProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete all activity?'),
        content: Text(
          'This deletes every recorded session on this device and cannot be '
          'undone. Your settings stay.'
          '${android ? ' Android keeps its own record of today, so today '
                    'will fill in again.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep it'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: ctx.colors.bad),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete everything'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    // Daily limits on a PC are measured from this data.
    if (!android &&
        !await askPassword(context, ref, to: 'delete your activity')) {
      return;
    }
    final db = await ref.read(databaseInitializerProvider.future);
    final service = ref.read(appUsageServiceProvider);
    // The session in progress is closed first, so it goes too.
    await service?.stopTracking();
    await db.clearAllSessions();
    if (!context.mounted) return;
    if (!ref.read(trackingPausedProvider)) service?.startTracking();
    ref.read(usageRevisionProvider.notifier).state++;
    showMessage(context, 'All activity deleted');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingGroup(
    title: 'Your data',
    children: [
      SettingRow(
        title: 'Export',
        detail: 'Save your activity as a spreadsheet file (CSV)',
        onTap: () => _export(context, ref),
      ),
      SettingRow(
        title: 'Import',
        detail: 'Add activity from a FocusTrack export',
        onTap: () => _import(context, ref),
      ),
      SettingRow(
        title: 'Delete all activity',
        danger: true,
        onTap: () => _clear(context, ref),
      ),
    ],
  );
}
