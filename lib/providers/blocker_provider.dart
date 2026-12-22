import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/models/block_rule.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/android_blocker.dart';
import 'package:focustrack/services/friend_lock.dart';

class BlockerState {
  final List<BlockRule> rules;

  /// Extra time given with the password: rule id -> until.
  final Map<String, DateTime> allowed;
  final FriendLock? lock;

  /// Wrong passwords in a row, and when the next try is accepted.
  final int misses;
  final DateTime? retryAt;

  const BlockerState({
    this.rules = const [],
    this.allowed = const {},
    this.lock,
    this.misses = 0,
    this.retryAt,
  });

  bool get isLocked => lock != null;

  /// "Sam" or "your friend".
  String get friend =>
      lock == null || lock!.friend.isEmpty ? 'your friend' : lock!.friend;

  BlockRule? ruleFor(String id) {
    for (final r in rules) {
      if (r.id == id) return r;
    }
    return null;
  }

  bool isAllowed(String id, DateTime now) => allowed[id]?.isAfter(now) ?? false;
}

enum PasswordResult { correct, wrong, wait }

/// Thrown when something that weakens blocking is tried without the password.
class LockedError extends Error {}

class BlockerNotifier extends Notifier<BlockerState> {
  static const _key = 'blocker';

  @override
  BlockerState build() {
    final json = ref.watch(sharedPreferencesProvider).getString(_key);
    if (json == null) return const BlockerState();
    final j = jsonDecode(json) as Map<String, dynamic>;
    DateTime time(Object? ms) => DateTime.fromMillisecondsSinceEpoch(ms as int);
    return BlockerState(
      rules: [
        for (final r in j['rules'] as List)
          BlockRule.fromJson(r as Map<String, dynamic>),
      ],
      allowed: {
        for (final e in (j['allowed'] as Map<String, dynamic>).entries)
          e.key: time(e.value),
      },
      lock: j['lock'] == null
          ? null
          : FriendLock.fromJson(j['lock'] as Map<String, dynamic>),
      misses: j['misses'] as int,
      retryAt: j['retryAt'] == null ? null : time(j['retryAt']),
    );
  }

  Future<void> _save(BlockerState next) async {
    state = next;
    await ref
        .read(sharedPreferencesProvider)
        .setString(
          _key,
          jsonEncode({
            'rules': next.rules,
            'allowed': {
              for (final e in next.allowed.entries)
                e.key: e.value.millisecondsSinceEpoch,
            },
            'lock': next.lock,
            'misses': next.misses,
            'retryAt': next.retryAt?.millisecondsSinceEpoch,
          }),
        );
    await pushToPhone();
  }

  /// Hands the rules to Android, which enforces them without the app open.
  Future<void> pushToPhone() async {
    if (!ref.read(isAndroidProvider)) return;
    await AndroidBlocker.setConfig(
      jsonEncode({
        'locked': state.isLocked,
        'friend': state.lock?.friend ?? '',
        // Only the salted hash, so uninstalling can ask for it without the app.
        'password': state.lock,
        'rules': state.rules,
        'allowed': {
          for (final e in state.allowed.entries)
            e.key: e.value.millisecondsSinceEpoch,
        },
      }),
    );
  }

  BlockerState _with({
    List<BlockRule>? rules,
    Map<String, DateTime>? allowed,
    int? misses,
  }) => BlockerState(
    rules: rules ?? state.rules,
    allowed: allowed ?? state.allowed,
    lock: state.lock,
    misses: misses ?? state.misses,
    retryAt: state.retryAt,
  );

  /// Whether [next] can be saved without the password.
  bool isFree(BlockRule next) {
    final current = state.ruleFor(next.id);
    return !state.isLocked || current == null || current.isTightenedBy(next);
  }

  /// Adds or replaces rules. [unlocked] means the password was just checked.
  Future<void> put(Iterable<BlockRule> next, {bool unlocked = false}) {
    if (!unlocked && !next.every(isFree)) throw LockedError();
    final ids = {for (final r in next) r.id};
    return _save(
      _with(
        rules: [
          for (final r in state.rules)
            if (!ids.contains(r.id)) r,
          ...next,
        ],
        allowed: {...state.allowed}..removeWhere((id, _) => ids.contains(id)),
      ),
    );
  }

  Future<void> remove(String id, {bool unlocked = false}) {
    if (state.isLocked && !unlocked) throw LockedError();
    return _save(
      _with(
        rules: [
          for (final r in state.rules)
            if (r.id != id) r,
        ],
        allowed: {...state.allowed}..remove(id),
      ),
    );
  }

  /// Lets a blocked app be used until [until].
  Future<void> allow(String id, DateTime until, {bool unlocked = false}) {
    if (state.isLocked && !unlocked) throw LockedError();
    return _save(_with(allowed: {...state.allowed, id: until}));
  }

  /// Turns daily limits from older versions, kept by app name, into rules.
  Future<void> importOldLimits(Map<String, String> phoneApps) async {
    const oldKey = 'app_limits';
    final prefs = ref.read(sharedPreferencesProvider);
    final json = prefs.getString(oldKey);
    if (json == null || phoneApps.isEmpty) return;
    final ids = {for (final e in phoneApps.entries) e.value: e.key};
    await put([
      for (final old in (jsonDecode(json) as List).cast<Map<String, dynamic>>())
        if (old['enabled'] != false)
          if (ids[old['appName']] case final id?)
            if (state.ruleFor(id) == null)
              BlockRule(
                id: id,
                name: old['appName'] as String,
                when: BlockWhen.limit,
                limitMinutes: old['limitMinutes'] as int,
              ),
    ]);
    await prefs.remove(oldKey);
  }

  Future<void> setLock(FriendLock lock) {
    if (state.isLocked) throw LockedError();
    return _save(
      BlockerState(rules: state.rules, allowed: state.allowed, lock: lock),
    );
  }

  Future<void> removeLock({required bool unlocked}) {
    if (!unlocked) throw LockedError();
    return _save(BlockerState(rules: state.rules, allowed: state.allowed));
  }

  /// Checks a password. After five misses each further miss doubles the wait,
  /// so guessing isn't a way out.
  Future<PasswordResult> check(String password) async {
    final lock = state.lock;
    if (lock == null) return PasswordResult.correct;
    final now = ref.read(clockProvider)();
    if (state.retryAt?.isAfter(now) ?? false) return PasswordResult.wait;
    if (await lock.matches(password)) {
      await _save(
        BlockerState(rules: state.rules, allowed: state.allowed, lock: lock),
      );
      return PasswordResult.correct;
    }
    final misses = state.misses + 1;
    await _save(
      BlockerState(
        rules: state.rules,
        allowed: state.allowed,
        lock: lock,
        misses: misses,
        retryAt: misses < 5
            ? null
            : now.add(Duration(minutes: 1 << (misses - 5).clamp(0, 6))),
      ),
    );
    return PasswordResult.wrong;
  }
}

final blockerProvider = NotifierProvider<BlockerNotifier, BlockerState>(
  BlockerNotifier.new,
);
