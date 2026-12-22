import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/providers/app_usage_provider.dart';
import 'package:focustrack/providers/database_provider.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/services/desktop_blocker.dart';
import 'package:focustrack/services/link_code.dart';
import 'package:focustrack/services/phone_link.dart';
import 'package:focustrack/services/windows_desktop.dart';

class PhoneSyncState {
  final bool running;

  /// Shown so the user can type it on the phone.
  final String? code;
  final List<String> addresses;
  final String? error;

  /// The connected phone, or null while waiting for it.
  final PhoneNow? phone;
  final String? lastDevice;
  final DateTime? lastSeen;

  const PhoneSyncState({
    this.running = false,
    this.code,
    this.addresses = const [],
    this.error,
    this.phone,
    this.lastDevice,
    this.lastSeen,
  });

  PhoneSyncState _with({
    required PhoneNow? phone,
    String? device,
    DateTime? seen,
  }) => PhoneSyncState(
    running: running,
    code: code,
    addresses: addresses,
    phone: phone,
    lastDevice: device ?? lastDevice,
    lastSeen: seen ?? lastSeen,
  );
}

/// Lets the paired phone send its usage to this PC. Off until the user turns
/// it on, and then on again each time FocusTrack starts.
class PhoneSyncController extends Notifier<PhoneSyncState> {
  static const _on = 'phone_link_on';
  static const _code = 'phone_link_code';
  static const _device = 'phone_link_device';
  static const _seen = 'phone_link_seen';

  PhoneLink? _link;

  /// Bumped by each start and stop, so an overtaken one gives up.
  int _turn = 0;

  @override
  PhoneSyncState build() {
    ref.onDispose(() => _link?.stop());
    final prefs = ref.read(sharedPreferencesProvider);
    final seen = prefs.getInt(_seen);
    return PhoneSyncState(
      lastDevice: prefs.getString(_device),
      lastSeen: seen == null ? null : DateTime.fromMillisecondsSinceEpoch(seen),
    );
  }

  /// Turns it back on if it was on when FocusTrack last closed.
  Future<void> resume() async {
    if (ref.read(sharedPreferencesProvider).getBool(_on) ?? false) {
      await start();
    }
  }

  Future<void> start() async {
    if (_link != null) return;
    final turn = ++_turn;
    final prefs = ref.read(sharedPreferencesProvider);
    var code = prefs.getString(_code);
    if (code == null || code.length != LinkCode.length) {
      code = LinkCode.random();
      await prefs.setString(_code, code);
    }
    await prefs.setBool(_on, true);
    final link = PhoneLink(
      database: await ref.read(databaseInitializerProvider.future),
      code: await LinkCode.of(code),
      onPhone: _phoneChanged,
      onSaved: () => ref.read(usageRevisionProvider.notifier).state++,
      onIcons: () => ref.read(iconRevisionProvider.notifier).state++,
      icons: await ref.read(iconStoreProvider.future),
      iconOf: (app) async {
        final path = ref.read(appPathsProvider)[app];
        final image = path == null ? null : await WindowsDesktop.icon(path);
        if (image == null) return null;
        final png = await image.toByteData(format: ImageByteFormat.png);
        image.dispose();
        return png?.buffer.asUint8List();
      },
      pcNow: () {
        final now = ref.read(appUsageNotifierProvider);
        return (status: now.status, app: now.currentApp, since: now.startTime);
      },
    );
    if (turn != _turn) return;
    _link = link;
    try {
      await link.start();
    } on SocketException {
      _link = null;
      state = PhoneSyncState(
        error: 'Port ${link.port} is in use by another program.',
        lastDevice: state.lastDevice,
        lastSeen: state.lastSeen,
      );
      return;
    }
    final addresses = await _addresses();
    if (turn != _turn) return link.stop();
    state = PhoneSyncState(
      running: true,
      code: link.code.pretty,
      addresses: addresses,
      phone: state.phone,
      lastDevice: state.lastDevice,
      lastSeen: state.lastSeen,
    );
  }

  Future<void> stop() async {
    _turn++;
    final link = _link;
    _link = null;
    await ref.read(sharedPreferencesProvider).setBool(_on, false);
    await link?.stop();
    state = PhoneSyncState(
      lastDevice: state.lastDevice,
      lastSeen: state.lastSeen,
    );
  }

  /// Unpairs every phone by changing the code.
  Future<void> newCode() async {
    await stop();
    await ref.read(sharedPreferencesProvider).remove(_code);
    await start();
  }

  void _phoneChanged(PhoneNow? now) {
    if (_link == null) return;
    final first = (state.phone == null) != (now == null);
    final time = DateTime.now();
    state = state._with(phone: now, device: now?.device, seen: time);
    // Saved when it comes and goes, not every few seconds.
    if (!first) return;
    final prefs = ref.read(sharedPreferencesProvider);
    unawaited(prefs.setInt(_seen, time.millisecondsSinceEpoch));
    if (now != null) unawaited(prefs.setString(_device, now.device));
  }

  /// Where this PC can be reached, most likely home network first.
  Future<List<String>> _addresses() async {
    final found = [
      for (final i in await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      ))
        for (final a in i.addresses)
          if (!a.isLoopback && !a.isLinkLocal)
            (i.name.toLowerCase(), a.address),
    ];
    bool virtual(String name) =>
        ['vethernet', 'vmware', 'virtual', 'wsl', 'vpn'].any(name.contains);
    return [
      for (final (name, address) in found)
        if (!virtual(name)) address,
    ];
  }
}

final phoneSyncProvider = NotifierProvider<PhoneSyncController, PhoneSyncState>(
  PhoneSyncController.new,
);
