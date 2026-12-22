import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/services/tracking_engine.dart';

/// Goes up whenever something worth redrawing was saved.
final usageRevisionProvider = StateProvider<int>((ref) => 0);

/// What the desktop tracker is doing right now.
class AppUsageNotifier extends StateNotifier<AppUsageState> {
  AppUsageNotifier() : super(const AppUsageState());

  void update(TrackingSnapshot snapshot) {
    if (!mounted) return;
    final next = AppUsageState(
      status: snapshot.status,
      currentApp: snapshot.app,
      startTime: snapshot.since,
    );
    if (next != state) state = next;
  }
}

class AppUsageState {
  final TrackingStatus status;
  final String? currentApp;
  final DateTime? startTime;

  const AppUsageState({
    this.status = TrackingStatus.stopped,
    this.currentApp,
    this.startTime,
  });

  bool get isTracking => currentApp != null;

  @override
  bool operator ==(Object other) =>
      other is AppUsageState &&
      other.status == status &&
      other.currentApp == currentApp &&
      other.startTime == startTime;

  @override
  int get hashCode => Object.hash(status, currentApp, startTime);
}

// Provider for the app usage notifier
final appUsageNotifierProvider =
    StateNotifierProvider<AppUsageNotifier, AppUsageState>((ref) {
      return AppUsageNotifier();
    });
