import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:focustrack/models/health_day.dart';

enum HealthAccess {
  /// Health Connect isn't on this phone.
  missing,

  /// It is, but FocusTrack may not read anything yet.
  none,
  ready,
}

/// Reads Health Connect through HealthReader.kt.
abstract final class AndroidHealth {
  static const _channel = MethodChannel('com.focustrack/usage_stats');

  static Future<HealthAccess> access() async {
    final status = await _channel.invokeMethod<String>('healthStatus');
    return HealthAccess.values.asNameMap()[status] ?? HealthAccess.none;
  }

  /// Opens Android's screen for it. The answer is known on returning. False
  /// when the phone has no such screen.
  static Future<bool> request() async {
    try {
      return await _channel.invokeMethod<bool>('requestHealth') ?? false;
    } on PlatformException {
      return false;
    }
  }

  static Future<HealthDay?> day(DateTime day) async {
    final json = await _channel.invokeMethod<String>('healthDay', {
      'from': day.millisecondsSinceEpoch,
      'to': DateTime(day.year, day.month, day.day + 1).millisecondsSinceEpoch,
    });
    return json == null
        ? null
        : HealthDay.fromJson(jsonDecode(json) as Map<String, dynamic>);
  }
}
