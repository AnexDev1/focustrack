import 'dart:math';

import 'package:focustrack/database/app_usage_database.dart';
import 'package:focustrack/services/window_tracker.dart';

enum TrackingStatus {
  /// Not running.
  stopped,

  /// The user is working in [TrackingSnapshot.app].
  active,

  /// No input, but the app in front is playing sound (film, call, stream).
  watching,

  /// No input for longer than the idle threshold.
  away,

  /// The PC is locked.
  locked,
}

/// What the engine is doing right now, for the UI.
class TrackingSnapshot {
  final TrackingStatus status;
  final String? app;
  final DateTime? since;

  const TrackingSnapshot(this.status, {this.app, this.since});
}

class _Span {
  final int id;
  final String key;
  final String app;
  final DateTime start;
  DateTime end;

  _Span(this.id, this.key, this.app, this.start) : end = start;
}

/// Turns "which window is in front" samples into accurate usage sessions.
///
/// Call [tick] about once a second. All decisions are made from the injected
/// clock and [WindowTracker], so the rules can be tested without waiting.
///
///  * Time away is removed back to the last input, not from when we noticed.
///  * Sleep, hibernation and clock changes end the session at the last tick.
///  * The open session is saved every few seconds, so a crash loses little.
class TrackingEngine {
  final AppUsageDatabase db;
  final WindowTracker tracker;
  final DateTime Function() clock;
  final Duration idleThreshold;
  final void Function(TrackingSnapshot snapshot)? onSnapshot;

  /// Called when saved data changed enough for screens to reload.
  final void Function()? onDataChanged;

  static const _maxTickGap = Duration(seconds: 15);
  static const _checkpointEvery = Duration(seconds: 5);
  static const _refreshEvery = Duration(seconds: 15);
  static const _overlayGrace = Duration(seconds: 3);
  static const _mediaPollAfter = Duration(seconds: 30);
  static const _mediaPollEvery = Duration(seconds: 5);

  /// Quiet scenes and pauses in a call shouldn't end the session.
  static const _silenceGrace = Duration(seconds: 60);

  /// Falling asleep in front of a playlist shouldn't count all night.
  static const _maxWatching = Duration(hours: 3);

  _Span? _current;

  /// Recently closed spans, kept so idle time can still be trimmed from them.
  final List<_Span> _recent = [];

  DateTime? _lastTick;
  DateTime? _lastCheckpoint;
  DateTime? _lastRefresh;
  DateTime? _overlaySince;
  DateTime? _lastMediaPoll;
  DateTime? _lastMediaHeard;

  TrackingEngine({
    required this.db,
    required this.tracker,
    this.clock = DateTime.now,
    this.idleThreshold = const Duration(minutes: 3),
    this.onSnapshot,
    this.onDataChanged,
  });

  /// Finishes sessions left open by a crash or forced shutdown.
  Future<void> recover() => db.closeOrphanedSessions();

  Future<void> tick() async {
    final now = clock();
    final last = _lastTick;
    if (last != null) {
      final gap = now.difference(last);
      if (gap > _maxTickGap || gap < const Duration(seconds: -2)) {
        await _close(last);
        _recent.clear();
        _overlaySince = null;
        _lastMediaHeard = null;
        _lastMediaPoll = null;
        _lastCheckpoint = null;
        _lastRefresh = null;
      }
    }
    _lastTick = now;

    final window = tracker.getActiveWindow();
    if (window != null && window.isLockScreen) {
      await _close(now);
      _emit(TrackingStatus.locked);
      return;
    }

    final idle = Duration(milliseconds: tracker.getIdleTimeMs());
    final lastInput = now.subtract(idle);
    _pollMedia(now, idle, window);

    var status = TrackingStatus.active;
    if (idle >= idleThreshold) {
      final heard = _lastMediaHeard;
      final watching =
          heard != null &&
          heard.isAfter(lastInput) &&
          now.difference(heard) <= _silenceGrace &&
          idle <= _maxWatching;
      if (!watching) {
        final cutoff = heard != null && heard.isAfter(lastInput)
            ? heard
            : lastInput;
        await _trimTo(cutoff);
        _emit(TrackingStatus.away);
        return;
      }
      status = TrackingStatus.watching;
    }

    if (window == null) {
      // Start menu, Alt+Tab and the taskbar take focus for a moment. Only
      // treat it as leaving the app if it lasts.
      final since = _overlaySince ??= now;
      if (now.difference(since) > _overlayGrace) {
        await _close(since);
        _emit(status);
      }
      return;
    }

    final overlaySince = _overlaySince;
    _overlaySince = null;

    final key = '${window.executableName}|${window.appName}';
    if (_current?.key != key) {
      await _close(overlaySince ?? now);
      await _open(key, window, now);
    } else {
      await _checkpoint(now);
    }
    _emit(status);
  }

  /// Saves and ends the open session.
  Future<void> stop() async {
    final last = _lastTick;
    if (last != null) {
      final now = clock();
      final gap = now.difference(last);
      await _close(gap > _maxTickGap || gap.isNegative ? last : now);
    }
    _recent.clear();
    _lastTick = null;
    _overlaySince = null;
    _emit(TrackingStatus.stopped);
  }

  void _pollMedia(DateTime now, Duration idle, WindowInfo? window) {
    if (window == null || idle < _mediaPollAfter || idle > _maxWatching) return;
    final last = _lastMediaPoll;
    if (last != null && now.difference(last) < _mediaPollEvery) return;
    _lastMediaPoll = now;
    if (tracker.isPlayingMedia(window)) _lastMediaHeard = now;
  }

  Future<void> _open(String key, WindowInfo window, DateTime now) async {
    final id = await db.openSession(
      appName: window.appName,
      windowTitle: window.windowTitle,
      start: now,
    );
    _current = _Span(id, key, window.appName, now);
    _lastCheckpoint = now;
    _changed(now);
  }

  Future<void> _checkpoint(DateTime now) async {
    final current = _current!;
    current.end = now;
    if (now.difference(_lastCheckpoint ?? current.start) >= _checkpointEvery) {
      _lastCheckpoint = now;
      await _save(current, isActive: true);
    }
    if (now.difference(_lastRefresh ?? current.start) >= _refreshEvery) {
      _changed(now);
    }
  }

  Future<void> _close(DateTime end) async {
    final current = _current;
    if (current == null) return;
    _current = null;
    current.end = end;
    await _save(current, isActive: false);

    final oldest = end.subtract(_maxWatching + idleThreshold);
    _recent
      ..removeWhere((s) => s.end.isBefore(oldest))
      ..add(current);
    _changed(end);
  }

  /// Ends tracking at [cutoff], also removing anything recorded after it (a
  /// popup can steal focus while nobody is there).
  Future<void> _trimTo(DateTime cutoff) async {
    final current = _current;
    if (current == null && _recent.isEmpty) return;
    if (current != null) {
      final now = _lastTick!;
      await _close(cutoff.isBefore(now) ? cutoff : now);
    }
    for (final span in _recent.where((s) => s.end.isAfter(cutoff))) {
      span.end = cutoff;
      await _save(span, isActive: false);
    }
    _recent.clear();
    _changed(cutoff);
  }

  Future<void> _save(_Span span, {required bool isActive}) async {
    final ms = max(0, span.end.difference(span.start).inMilliseconds);
    if (ms == 0 && !isActive) {
      await db.deleteSession(span.id);
    } else {
      await db.saveSessionEnd(
        span.id,
        end: span.end,
        durationMs: ms,
        isActive: isActive,
      );
    }
  }

  void _changed(DateTime now) {
    _lastRefresh = now;
    onDataChanged?.call();
  }

  void _emit(TrackingStatus status) => onSnapshot?.call(
    TrackingSnapshot(status, app: _current?.app, since: _current?.start),
  );
}
