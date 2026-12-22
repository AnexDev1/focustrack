import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/format.dart';
import 'package:focustrack/app/phone_live.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/providers/app_usage_provider.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/services/android_usage_service.dart';
import 'package:focustrack/services/mobile_usage_sync.dart';
import 'package:focustrack/services/sync_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saved so the choice survives a restart; read in main().
const backgroundTrackingKey = 'background_tracking';

/// The Android permissions FocusTrack uses, and what each one is for.
class PhoneAccessSettings extends ConsumerStatefulWidget {
  /// Onboarding shows a few at a time.
  final bool usage, others;
  const PhoneAccessSettings({super.key, this.usage = true, this.others = true});

  @override
  ConsumerState<PhoneAccessSettings> createState() =>
      _PhoneAccessSettingsState();
}

class _PhoneAccessSettingsState extends ConsumerState<PhoneAccessSettings> {
  late final AppLifecycleListener _lifecycle;
  bool? _usage, _notifications, _overlay, _battery;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _check);
    _check();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final [usage, notifications, overlay, limited] = await Future.wait([
      AndroidUsageStatsService.hasPermission(),
      AndroidUsageStatsService.hasNotificationPermission(),
      AndroidUsageStatsService.hasOverlayPermission(),
      AndroidUsageStatsService.isBatteryOptimized(),
    ]);
    if (!mounted) return;
    final hadUsage = _usage ?? usage;
    setState(() {
      _usage = usage;
      _notifications = notifications;
      _overlay = overlay;
      _battery = !limited;
    });
    // Reads the days before the permission was there.
    if (usage && !hadUsage) {
      ref.invalidate(usagePermissionProvider);
      await (await ref.read(mobileUsageSyncProvider.future)).catchUp();
      if (mounted) ref.read(usageRevisionProvider.notifier).state++;
    }
  }

  Widget _row(
    String title,
    String detail,
    bool? granted,
    Future<void> Function() request,
  ) => SettingRow(
    title: title,
    detail: detail,
    trailing: switch (granted) {
      null => null,
      true => Text(
        'On',
        style: context.text.bodyStrong.copyWith(color: context.colors.good),
      ),
      false => OutlinedButton(
        onPressed: () async {
          await request();
          await _check();
        },
        child: const Text('Turn on'),
      ),
    },
  );

  @override
  Widget build(BuildContext context) => SettingGroup(
    title: 'Access',
    children: [
      if (widget.usage)
        _row(
          'Usage access',
          'Tells FocusTrack which app was open and when. Nothing works '
              'without it.',
          _usage,
          AndroidUsageStatsService.requestPermission,
        ),
      if (widget.others) ...[
        _row(
          'Show over other apps',
          'Lets the blocker cover an app that is blocked.',
          _overlay,
          AndroidUsageStatsService.requestOverlayPermission,
        ),
        _row(
          'Notifications',
          'Tells you before a limit is reached.',
          _notifications,
          AndroidUsageStatsService.requestNotificationPermission,
        ),
        _row(
          'Run without battery limits',
          'Keeps recording, blocking and the PC connection going while '
              'FocusTrack is closed.',
          _battery,
          AndroidUsageStatsService.requestBatteryOptimization,
        ),
      ],
    ],
  );
}

class PhoneAlertSettings extends ConsumerStatefulWidget {
  const PhoneAlertSettings({super.key});

  @override
  ConsumerState<PhoneAlertSettings> createState() => _PhoneAlertSettingsState();
}

class _PhoneAlertSettingsState extends ConsumerState<PhoneAlertSettings> {
  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(sharedPreferencesProvider);
    return SettingGroup(
      title: 'Notifications',
      children: [
        for (final (key, title, detail) in const [
          (
            'notif_long_use',
            'Long stretches',
            'After an hour in one app without a break. Never for maps or calls.',
          ),
          (
            'notif_late',
            'Late at night',
            'Once a night, when you are still on your phone after midnight or '
                'past your bedtime.',
          ),
          (
            'notif_morning',
            'Morning summary',
            "Yesterday's screen time, compared with your usual. Silent.",
          ),
        ])
          SettingRow(
            title: title,
            detail: detail,
            trailing: Switch(
              value: prefs.getBool(key) ?? true,
              onChanged: (on) async {
                await prefs.setBool(key, on);
                if (mounted) setState(() {});
              },
            ),
          ),
        SettingRow(
          title: 'Run in the background',
          detail:
              'Starts with your phone, keeps your PC up to date and sends these '
              "notifications. Android requires one that stays; it shows today's "
              'screen time.',
          trailing: Switch(
            value: prefs.getBool(backgroundTrackingKey) ?? true,
            onChanged: (on) async {
              await prefs.setBool(backgroundTrackingKey, on);
              on
                  ? await AndroidUsageStatsService.startForegroundService()
                  : await AndroidUsageStatsService.stopForegroundService();
              if (mounted) setState(() {});
            },
          ),
        ),
      ],
    );
  }
}

/// Connects this phone to FocusTrack on a PC.
class PhoneSyncSettings extends StatefulWidget {
  const PhoneSyncSettings({super.key});

  @override
  State<PhoneSyncSettings> createState() => _PhoneSyncSettingsState();
}

class _PhoneSyncSettingsState extends State<PhoneSyncSettings> {
  late final Timer _timer;
  String _code = '', _address = '';
  LinkStatus? _status;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _load());
    _load();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final pairing = await SyncClient.pairing();
    final status = await SyncClient.status();
    if (!mounted) return;
    setState(() {
      _code = pairing.code;
      _address = pairing.address;
      _status = status;
    });
  }

  Future<void> _edit() async {
    final entered = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _PairDialog(_code, _address),
    );
    if (entered == null) return;
    final (code, address) = entered;
    if (code.isNotEmpty) {
      // The connection lives in the background service.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(backgroundTrackingKey, true);
    }
    await SyncClient.pair(code, address: address);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final status = _status;
    final last = status?.last;
    final seen = last == null
        ? ''
        : ' Last sent ${ago(context, last, DateTime.now())}.';
    return SettingGroup(
      title: 'PC',
      children: [
        if (_code.isEmpty)
          SettingRow(
            title: 'Connect to my PC',
            detail:
                'On your PC, open FocusTrack, then Settings, and turn on '
                'Connect my phone. Type the code it shows here.',
            trailing: Text(
              'Enter code',
              style: context.text.bodyStrong.copyWith(color: c.accentText),
            ),
            onTap: _edit,
          )
        else
          SettingRow(
            title: switch (status?.state) {
              LinkState.connected => 'Connected to ${status!.pc}',
              LinkState.code => 'The code is not right',
              LinkState.access => 'Waiting for usage access',
              LinkState.off => 'Not running',
              _ => 'Looking for your PC',
            },
            detail: switch (status?.state) {
              LinkState.connected => 'Each shows the other live.',
              LinkState.code =>
                'Your PC may have made a new one. Check it and type it again.',
              LinkState.access => 'Turn it on under Access above.',
              LinkState.off => 'Turn on Run in the background above.',
              _ =>
                'Open FocusTrack on your PC, with both on the same Wi-Fi. '
                    'If this takes over a minute, tap Change and type the '
                    'address your PC shows.$seen',
            },
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (status?.state == LinkState.connected) ...[
                  const LiveDot(),
                  const SizedBox(width: Space.m),
                ],
                Text('Change', style: context.text.muted),
              ],
            ),
            onTap: _edit,
          ),
      ],
    );
  }
}

class _PairDialog extends StatefulWidget {
  final String code, address;
  const _PairDialog(this.code, this.address);

  @override
  State<_PairDialog> createState() => _PairDialogState();
}

class _PairDialogState extends State<_PairDialog> {
  late final _code = TextEditingController(text: widget.code);
  late final _address = TextEditingController(text: widget.address);
  late bool _byAddress = widget.address.isNotEmpty;
  String? _codeError, _addressError;

  @override
  void dispose() {
    _code.dispose();
    _address.dispose();
    super.dispose();
  }

  void _save() {
    final code = SyncClient.parseCode(_code.text);
    final address = _byAddress ? _address.text.trim() : '';
    setState(() {
      _codeError = code == null ? 'The code has 8 letters and digits' : null;
      _addressError = address.isNotEmpty && !SyncClient.isAddress(address)
          ? 'Enter it like 192.168.1.20'
          : null;
    });
    if (code == null || _addressError != null) return;
    Navigator.pop(context, (code, address));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Connect to my PC'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _code,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            labelText: 'Code on your PC',
            hintText: 'ABCD-2345',
            errorText: _codeError,
            fillColor: context.colors.canvas,
          ),
        ),
        const SizedBox(height: Space.m),
        if (_byAddress)
          TextField(
            controller: _address,
            keyboardType: TextInputType.url,
            autocorrect: false,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              labelText: 'PC address',
              hintText: '192.168.1.20',
              errorText: _addressError,
              fillColor: context.colors.canvas,
            ),
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _byAddress = true),
              child: const Text("My PC isn't found"),
            ),
          ),
      ],
    ),
    actions: [
      if (widget.code.isNotEmpty)
        TextButton(
          onPressed: () => Navigator.pop(context, ('', '')),
          child: const Text('Disconnect'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Connect')),
    ],
  );
}
