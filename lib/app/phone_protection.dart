import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/blocker_flows.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/providers/blocker_provider.dart';
import 'package:focustrack/services/android_blocker.dart';

final phoneProtectionProvider = FutureProvider<PhoneProtection>(
  (ref) => AndroidBlocker.protection(),
);

/// The two Android switches that make blocking hold.
class PhoneProtectionPanel extends ConsumerStatefulWidget {
  const PhoneProtectionPanel({super.key});

  @override
  ConsumerState<PhoneProtectionPanel> createState() =>
      _PhoneProtectionPanelState();
}

class _PhoneProtectionPanelState extends ConsumerState<PhoneProtectionPanel> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // The switches are in Android's settings; look again on the way back.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(phoneProtectionProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Lets the protected settings pages open for a few minutes.
  Future<bool> _unlockSettings() async {
    if (!ref.read(blockerProvider).isLocked) return true;
    if (!await askPassword(
      context,
      ref,
      to: "open FocusTrack's pages in Android settings",
    )) {
      return false;
    }
    await AndroidBlocker.allowSettings(5);
    return true;
  }

  Future<void> _change(Future<void> Function() change) async {
    if (!await _unlockSettings()) return;
    await change();
    ref.invalidate(phoneProtectionProvider);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(phoneProtectionProvider).valueOrNull;
    if (state == null) return const SizedBox.shrink();
    final locked = ref.watch(blockerProvider).isLocked;
    Widget on() => Text(
      'On',
      style: context.text.bodyStrong.copyWith(color: context.colors.good),
    );
    Widget turnOn(Future<void> Function() request) => OutlinedButton(
      onPressed: () => _change(request),
      child: const Text('Turn on'),
    );

    return SettingGroup(
      title: 'Protection',
      children: [
        SettingRow(
          title: 'Watch for blocked apps',
          detail: state.watching
              ? 'Closes blocked apps at once, and guards the settings that '
                    'would switch FocusTrack off.'
              : 'In the list that opens, choose FocusTrack and switch it on. '
                    'If Android calls it a restricted setting, open App info '
                    'for FocusTrack, then the menu at the top, and allow '
                    'restricted settings.',
          trailing: state.watching
              ? on()
              : turnOn(AndroidBlocker.requestWatching),
        ),
        SettingRow(
          title: 'Ask for the password to uninstall',
          detail: locked
              ? 'Uninstalling, force stopping or turning this off then needs '
                    "your friend's password."
              : 'Turns on when a friend sets the password. Until then '
                    'FocusTrack uninstalls like any other app.',
          trailing: !locked
              ? null
              : state.admin
              ? on()
              : turnOn(AndroidBlocker.requestAdmin),
        ),
        if (locked)
          SettingRow(
            title: "Open FocusTrack's Android settings",
            detail: 'Unlocks those pages for 5 minutes, with the password.',
            onTap: () async {
              if (await _unlockSettings() && context.mounted) {
                showMessage(context, 'Open for the next 5 minutes');
              }
            },
          ),
      ],
    );
  }
}
