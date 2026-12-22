import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:focustrack/services/link_code.dart';
import 'package:focustrack/services/tracking_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum LinkState {
  /// Not paired, or not running in the background.
  off,

  /// Waiting for usage access.
  access,
  searching,
  connected,

  /// The PC answered, but has another code.
  code,
}

class LinkStatus {
  final LinkState state;

  /// The PC's name, once connected.
  final String pc;

  /// When this phone last sent something.
  final DateTime? last;

  /// What the PC is doing. Null while apart, or with an older FocusTrack there.
  final TrackingStatus? pcStatus;
  final String? pcApp;
  final DateTime? pcSince;

  /// Up to when the PC's history has arrived.
  final DateTime? pcSeen;

  /// Whether days of the PC are ready for [SyncClient.nextPcDay].
  final bool waiting;

  /// Goes up with each icon that arrives.
  final int icons;

  const LinkStatus({
    required this.state,
    this.pc = '',
    this.last,
    this.pcStatus,
    this.pcApp,
    this.pcSince,
    this.pcSeen,
    this.waiting = false,
    this.icons = 0,
  });
}

/// The phone's side of the connection to a PC. LiveSync.kt does the work, so
/// it goes on while the app is closed; this only sets it up and reads it.
abstract final class SyncClient {
  static const _channel = MethodChannel('com.focustrack/usage_stats');
  // Read by LiveSync.kt.
  static const _code = 'sync_code';
  static const _typed = 'sync_address_typed';
  static const _found = 'sync_server_address';
  static const _last = 'sync_last_timestamp';

  static Future<({String code, String address})> pairing() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      code: prefs.getString(_code) ?? '',
      address: prefs.getString(_typed) ?? '',
    );
  }

  /// [address] is only needed on networks where the PC can't be found.
  static Future<void> pair(String code, {String address = ''}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_code, code);
    await prefs.setString(_typed, address);
    await prefs.remove(_found);
    await _channel.invokeMethod('restartSync');
  }

  static Future<void> unpair() => pair('');

  static Future<LinkStatus> status() async {
    final s = await _channel.invokeMapMethod<String, Object?>('syncStatus');
    final prefs = await SharedPreferences.getInstance();
    // Written by LiveSync.kt behind this copy's back.
    await prefs.reload();
    final last = prefs.getInt(_last);
    DateTime? time(Object? ms) =>
        ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
    return LinkStatus(
      state: LinkState.values.asNameMap()[s?['state']] ?? LinkState.off,
      pc: s?['pc'] as String? ?? '',
      last: time(last),
      pcStatus: TrackingStatus.values.asNameMap()[s?['pcStatus']],
      pcApp: s?['pcApp'] as String?,
      pcSince: time(s?['pcSince']),
      pcSeen: time(s?['pcUntil']),
      waiting: s?['pcWaiting'] == true,
      icons: s?['icons'] as int? ?? 0,
    );
  }

  /// The oldest day of the PC that isn't in the database yet, for `savePcDay`.
  static Future<Map<String, dynamic>?> nextPcDay() async {
    final json = await _channel.invokeMethod<String>('nextPcDay');
    return json == null ? null : jsonDecode(json) as Map<String, dynamic>;
  }

  static Future<void> pcDayDone(Map<String, dynamic> day) => _channel
      .invokeMethod('pcDayDone', {'from': day['from'], 'at': day['at']});

  /// The code as typed, or null if it can't be one.
  static String? parseCode(String typed) {
    final code = typed.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    return code.length == LinkCode.length ? code : null;
  }

  /// "192.168.1.20", with or without a port.
  static bool isAddress(String typed) {
    final uri = Uri.tryParse('tcp://$typed');
    return uri != null && uri.host.isNotEmpty && uri.path.isEmpty;
  }
}
