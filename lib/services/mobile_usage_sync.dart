import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/database/app_usage_database.dart';
import 'package:focustrack/providers/database_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/android_health.dart';
import 'package:focustrack/services/android_usage_service.dart';
import 'package:focustrack/services/phone_link.dart';
import 'package:focustrack/services/sync_client.dart';

/// Copies what Android recorded into FocusTrack's own database.
class MobileUsageSyncService {
  final AppUsageDatabase _database;
  final bool _isAndroid;
  bool _caughtUp = false;
  Future<void>? _running;
  Future<bool>? _importing;

  MobileUsageSyncService(this._database, {required bool isAndroid})
    : _isAndroid = isAndroid;

  Future<void> syncNow() =>
      _running ??= _sync().whenComplete(() => _running = null);

  Future<void> _sync() async {
    if (!_isAndroid || !await AndroidUsageStatsService.hasPermission()) return;
    final now = DateTime.now();
    // Android keeps about a week, so days when the app stayed closed are
    // still there the first time it opens.
    for (var ago = _caughtUp ? 0 : 6; ago >= 0; ago--) {
      final from = DateTime(now.year, now.month, now.day - ago);
      final day = await AndroidUsageStatsService.getDay(from);
      // It may also have forgotten; then what was saved before is better.
      if (day != null && (ago == 0 || (day['sessions'] as List).isNotEmpty)) {
        await savePhoneDay(_database, day);
      }
      final health = await AndroidHealth.day(from);
      if (health != null) await _database.saveHealthDay(health);
    }
    _caughtUp = true;
  }

  /// Takes over the days of the PC that LiveSync.kt received. True if any.
  Future<bool> importPcDays() =>
      _importing ??= _importPcDays().whenComplete(() => _importing = null);

  Future<bool> _importPcDays() async {
    if (!_isAndroid) return false;
    // Four weeks at most, and new copies of today may come in meanwhile.
    for (var taken = 0; taken < 40; taken++) {
      final day = await SyncClient.nextPcDay();
      if (day == null) return taken > 0;
      await savePcDay(_database, day);
      await SyncClient.pcDayDone(day);
    }
    return true;
  }

  /// Reads the whole week again, after a permission was given.
  Future<void> catchUp() {
    _caughtUp = false;
    return syncNow();
  }
}

final mobileUsageSyncProvider = FutureProvider<MobileUsageSyncService>(
  (ref) async => MobileUsageSyncService(
    await ref.read(databaseInitializerProvider.future),
    isAndroid: ref.read(isAndroidProvider),
  ),
);

/// Provider to track permission state.
final usagePermissionProvider = FutureProvider<bool>((ref) async {
  if (!ref.watch(isAndroidProvider)) return true; // Desktop doesn't need this
  return AndroidUsageStatsService.hasPermission();
});

final healthAccessProvider = FutureProvider<HealthAccess>((ref) async {
  if (!ref.watch(isAndroidProvider)) return HealthAccess.ready;
  return AndroidHealth.access();
});
