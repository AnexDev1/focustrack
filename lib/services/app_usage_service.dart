import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/providers/app_usage_provider.dart';
import 'package:focustrack/providers/database_provider.dart';
import 'package:focustrack/services/tracking_engine.dart';
import 'package:focustrack/services/window_tracker.dart';

/// Drives the [TrackingEngine] on a timer.
class AppUsageService {
  final Future<TrackingEngine> Function() _createEngine;
  TrackingEngine? _engine;
  Timer? _timer;

  /// All engine calls run one after another through this.
  Future<void> _pending = Future.value();
  bool _ticking = false;

  AppUsageService(this._createEngine);

  Future<void> startTracking() => _enqueue(() async {
    if (_timer != null) return;
    if (_engine == null) {
      final engine = await _createEngine();
      await engine.recover();
      _engine = engine;
    }
    // Windows is polled in-process; other platforms launch helper commands.
    _timer = Timer.periodic(
      Duration(seconds: Platform.isWindows ? 1 : 2),
      (_) => _tick(),
    );
    await _engine!.tick();
  });

  Future<void> stopTracking() {
    _timer?.cancel();
    _timer = null;
    return _enqueue(() async => _engine?.stop());
  }

  void _tick() {
    if (_ticking) return;
    _ticking = true;
    _enqueue(() async {
      if (_timer != null) await _engine?.tick();
    }).whenComplete(() => _ticking = false);
  }

  Future<void> _enqueue(Future<void> Function() action) {
    return _pending = _pending.then((_) => action()).catchError((
      Object error,
      StackTrace stack,
    ) {
      // One failed sample must not end tracking for the day.
      debugPrint('Tracking error: $error\n$stack');
    });
  }
}

/// Desktop only. On Android, MobileUsageSyncService handles tracking.
final appUsageServiceProvider = Provider<AppUsageService?>((ref) {
  if (Platform.isAndroid || Platform.isIOS) return null;
  final service = AppUsageService(() async {
    final database = await ref.read(databaseInitializerProvider.future);
    return TrackingEngine(
      db: database,
      tracker: WindowTrackerImpl(),
      onSnapshot: ref.read(appUsageNotifierProvider.notifier).update,
      onDataChanged: () => ref.read(usageRevisionProvider.notifier).state++,
    );
  });
  ref.onDispose(service.stopTracking);
  return service;
});
