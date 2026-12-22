import 'package:flutter/services.dart';

/// What protects the blocker on this phone.
class PhoneProtection {
  /// The accessibility service: sees which app opens, and closes the settings
  /// pages that would switch FocusTrack off.
  final bool watching;

  /// Device admin: Android refuses to uninstall or force stop the app.
  final bool admin;

  const PhoneProtection({this.watching = false, this.admin = false});
  bool get complete => watching && admin;
}

/// Talks to the native blocker (BlockGuard.kt).
abstract final class AndroidBlocker {
  static const _channel = MethodChannel('com.focustrack/blocker');

  static Future<void> setConfig(String json) =>
      _channel.invokeMethod('setConfig', json);

  static Future<PhoneProtection> protection() async {
    final m = await _channel.invokeMapMethod<String, bool>('protection');
    return PhoneProtection(
      watching: m?['watching'] ?? false,
      admin: m?['admin'] ?? false,
    );
  }

  static Future<void> requestWatching() =>
      _channel.invokeMethod('requestWatching');
  static Future<void> requestAdmin() => _channel.invokeMethod('requestAdmin');
  static Future<void> removeAdmin() => _channel.invokeMethod('removeAdmin');

  /// Opens FocusTrack's settings pages for [minutes], after the password.
  static Future<void> allowSettings(int minutes) =>
      _channel.invokeMethod('allowSettings', minutes);

  /// The app whose block screen sent the user here, once.
  static Future<String?> takeUnlockRequest() =>
      _channel.invokeMethod<String>('takeUnlockRequest');

  /// Apps with a launcher icon that are safe to block: package -> name.
  static Future<Map<String, String>> launchableApps() async =>
      await _channel.invokeMapMethod<String, String>('launchableApps') ??
      const {};

  static Future<Uint8List?> icon(String package) =>
      _channel.invokeMethod<Uint8List>('icon', package);
}
