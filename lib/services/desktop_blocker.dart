import 'dart:async';
import 'dart:convert';
import 'dart:math' show max;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/models/block_rule.dart';
import 'package:focustrack/providers/blocker_provider.dart';
import 'package:focustrack/providers/database_provider.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/usage_summary.dart';
import 'package:focustrack/services/window_tracker.dart';
import 'package:focustrack/services/windows_desktop.dart';

/// Where each PC app's program is, by app name. Filled in as apps are used,
/// for their icons.
final appPathsProvider = NotifierProvider<AppPaths, Map<String, String>>(
  AppPaths.new,
);

class AppPaths extends Notifier<Map<String, String>> {
  static const _key = 'app_paths';

  @override
  Map<String, String> build() {
    final json = ref.watch(sharedPreferencesProvider).getString(_key);
    return json == null ? const {} : Map.from(jsonDecode(json) as Map);
  }

  void remember(Map<String, String> paths) {
    if (paths.entries.every((e) => state[e.key] == e.value)) return;
    state = {...state, ...paths};
    ref.read(sharedPreferencesProvider).setString(_key, jsonEncode(state));
  }
}

/// The blocked app someone just tried to open on this PC.
final blockNoticeProvider = StateProvider<BlockRule?>((ref) => null);

/// Windows needs these to stay usable, so they can't be blocked.
const _neverBlocked = {
  'focustrack',
  'desktop',
  'file explorer',
  'settings',
  'task manager',
  'windows security',
  'windows explorer',
  'shellhost',
  'file picker ui host',
  'microsoft edge webview2',
};

bool canBlockOnPc(String app) =>
    !_neverBlocked.contains(app.trim().toLowerCase());

/// Watches the app in front and puts blocked ones away. It has its own timer,
/// so pausing recording doesn't pause blocking.
class DesktopBlocker {
  final Ref _ref;
  final WindowTracker _tracker;
  final void Function(int window) _putAway;
  Timer? _timer;
  bool _busy = false;

  Map<String, int> _used = const {};
  DateTime? _usedAt;
  final _warned = <String>{};

  DesktopBlocker(
    this._ref, {
    WindowTracker? tracker,
    void Function(int window)? putAway,
  }) : _tracker = tracker ?? WindowTrackerImpl(),
       _putAway = putAway ?? WindowsDesktop.block;

  void start() {
    if (_timer != null) return;
    final tracker = _tracker;
    if (tracker is WindowTrackerImpl) {
      _ref.read(appPathsProvider.notifier).remember(tracker.openApps());
    }
    _ref.listen(
      blockerProvider.select((b) => b.isLocked),
      (_, locked) => WindowsDesktop.setLocked(locked),
      fireImmediately: true,
    );
    _timer = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (_busy) return;
      _busy = true;
      try {
        await check();
      } catch (error) {
        // One failed look must not end blocking.
        debugPrint('Blocking error: $error');
      } finally {
        _busy = false;
      }
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  @visibleForTesting
  Future<void> check() async {
    final now = _ref.read(clockProvider)();
    await _checkTotal(now);
    final window = _tracker.getActiveWindow();
    if (window == null || window.isLockScreen) return;
    final path = window.executablePath;
    if (path != null && window.appName != 'Desktop') {
      _ref.read(appPathsProvider.notifier).remember({window.appName: path});
    }

    final blocker = _ref.read(blockerProvider);
    final rule = blocker.ruleFor(window.appName.trim().toLowerCase());
    if (rule == null || !canBlockOnPc(rule.id)) return;
    if (blocker.isAllowed(rule.id, now)) return;

    var used = 0;
    if (rule.when == BlockWhen.limit) {
      used = (await _usage(now))[rule.id] ?? 0;
      final left = rule.limitMinutes * 60000 - used;
      if (left > 0 &&
          left <= 5 * 60000 &&
          rule.limitMinutes >= 10 &&
          _warned.add('${rule.id} ${dayOf(now)} ${rule.limitMinutes}')) {
        WindowsDesktop.notify(
          '5 minutes left on ${rule.name}',
          'After that it is blocked until midnight.',
        );
      }
    }
    if (!rule.blocks(now, used)) return;
    _ref.read(blockNoticeProvider.notifier).state = rule;
    _putAway(window.handle);
  }

  Future<void> _checkTotal(DateTime now) async {
    final limit = _ref.read(settingsProvider).screenLimitMs;
    if (limit == 0) return;
    final used = await _usage(now);
    final left = limit - used.values.fold(0, (a, b) => a + b);
    if (left > 15 * 60000) return;
    final day = '${dayOf(now)} $limit';
    if (left <= 0) {
      if (!_warned.add('total $day')) return;
      WindowsDesktop.notify(
        "You've used your ${formatDuration(limit)} for today",
        _mostUsed(used),
      );
    } else if (limit >= 3600000 && _warned.add('soon $day')) {
      WindowsDesktop.notify(
        '${max(1, left ~/ 60000)} minutes left of your ${formatDuration(limit)}',
        _mostUsed(used),
      );
    }
  }

  String _mostUsed(Map<String, int> used) {
    // Keys are lower case; the running apps know how they are written.
    final names = {
      for (final name in _ref.read(appPathsProvider).keys)
        name.toLowerCase(): name,
    };
    final top = used.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return 'Most used: ${[for (final e in top.take(3)) '${names[e.key] ?? e.key} ${formatDuration(e.value)}'].join(', ')}.';
  }

  /// Read every few seconds at most; the tracker saves about that often.
  Future<Map<String, int>> _usage(DateTime now) async {
    final at = _usedAt;
    if (at != null &&
        dayOf(at) == dayOf(now) &&
        now.difference(at).abs() < const Duration(seconds: 5)) {
      return _used;
    }
    final db = await _ref.read(databaseInitializerProvider.future);
    _usedAt = now;
    return _used = await usedToday(db, now, source: 'desktop');
  }
}

/// Null where blocking isn't done from here: Android does it natively.
final desktopBlockerProvider = Provider<DesktopBlocker?>((ref) {
  if (!WindowsDesktop.available) return null;
  final blocker = DesktopBlocker(ref);
  ref.onDispose(blocker.stop);
  return blocker;
});
