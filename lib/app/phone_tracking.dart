import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/design/components.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/providers/app_usage_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/android_usage_service.dart';
import 'package:focustrack/services/mobile_usage_sync.dart';

/// Reads the latest usage from Android and refreshes the screens.
Future<void> syncPhone(WidgetRef ref) async {
  final sync = await ref.read(mobileUsageSyncProvider.future);
  await sync.syncNow();
  if (!ref.context.mounted) return;
  ref.read(usageRevisionProvider.notifier).state++;
}

/// Asks for usage access, the one permission the phone app can't work without.
class PhoneAccessNotice extends ConsumerWidget {
  const PhoneAccessNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(isAndroidProvider) ||
        (ref.watch(usagePermissionProvider).valueOrNull ?? true)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.xl),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Turn on usage access', style: context.text.heading),
            const SizedBox(height: Space.xs),
            Text(
              'Android then tells FocusTrack which app was open and when. '
              'It never sees what is inside your apps. In the list that '
              'opens, choose FocusTrack and switch it on.',
              style: context.text.muted,
            ),
            const SizedBox(height: Space.l),
            const FilledButton(
              onPressed: AndroidUsageStatsService.requestPermission,
              child: Text('Open settings'),
            ),
          ],
        ),
      ),
    );
  }
}
