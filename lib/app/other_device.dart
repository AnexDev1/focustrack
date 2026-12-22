import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/providers/app_usage_provider.dart';
import 'package:focustrack/providers/database_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/mobile_usage_sync.dart';
import 'package:focustrack/services/sync_client.dart';
import 'package:focustrack/services/sync_controller.dart';
import 'package:focustrack/services/tracking_engine.dart';

/// The paired device, seen from this one: the phone on a PC, the PC on a phone.
class OtherDevice {
  final String name;
  final bool live;

  /// The app in front, and since when.
  final String? app;
  final DateTime? since;

  /// What it does when no app is in use, such as "Screen off".
  final String idle;

  /// Up to when its history is known, if it ever was connected.
  final DateTime? seen;

  const OtherDevice({
    required this.name,
    this.live = false,
    this.app,
    this.since,
    this.idle = '',
    this.seen,
  });
}

/// The connection as LiveSync.kt sees it, on a phone. Also takes over the days
/// of the PC that came in, so its numbers move while someone looks.
final pcLinkProvider = StreamProvider.autoDispose<LinkStatus>((ref) {
  final out = StreamController<LinkStatus>();
  var busy = false;
  var icons = 0;
  Future<void> look() async {
    final state = WidgetsBinding.instance.lifecycleState;
    if (busy || (state != null && state != AppLifecycleState.resumed)) return;
    busy = true;
    try {
      final status = await SyncClient.status();
      if (status.waiting) {
        final sync = await ref.read(mobileUsageSyncProvider.future);
        if (await sync.importPcDays() && !out.isClosed) {
          ref.read(usageRevisionProvider.notifier).state++;
        }
      }
      if (out.isClosed) return;
      if (status.icons != icons) {
        icons = status.icons;
        ref.read(iconRevisionProvider.notifier).state++;
      }
      out.add(status);
    } on Exception {
      // Asked again in a moment.
    } finally {
      busy = false;
    }
  }

  final timer = Timer.periodic(const Duration(seconds: 2), (_) => look());
  ref.onDispose(() {
    timer.cancel();
    out.close();
  });
  look();
  return out.stream;
});

/// Null until another device was connected.
final otherDeviceProvider = Provider.autoDispose<OtherDevice?>((ref) {
  if (!ref.watch(isAndroidProvider)) {
    final sync = ref.watch(phoneSyncProvider);
    final now = sync.phone;
    if (now == null && sync.lastSeen == null) return null;
    return OtherDevice(
      name: now?.device ?? sync.lastDevice ?? 'Phone',
      live: now != null,
      app: now?.app,
      since: now?.since,
      idle: now?.screenOn ?? false ? 'In use' : 'Screen off',
      seen: sync.lastSeen,
    );
  }
  final pc = ref.watch(pcLinkProvider).valueOrNull;
  if (pc == null || (pc.pcStatus == null && pc.pcSeen == null)) return null;
  return OtherDevice(
    name: pc.pc.isEmpty ? 'PC' : pc.pc,
    live: pc.state == LinkState.connected && pc.pcStatus != null,
    app: pc.pcApp,
    since: pc.pcApp == null ? null : pc.pcSince,
    idle: switch (pc.pcStatus) {
      TrackingStatus.away => 'Nobody at it',
      TrackingStatus.locked => 'Locked',
      TrackingStatus.stopped => 'Not recording',
      _ => 'In use',
    },
    seen: pc.pcSeen,
  );
});
