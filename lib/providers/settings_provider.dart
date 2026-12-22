import 'dart:convert';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/models/app_category.dart';
import 'package:focustrack/providers/app_usage_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Set in main() once loaded, so screens never wait for settings.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('Set in main()'),
);

class Settings {
  final ThemeMode theme;

  /// Screen time to stay under each day, in minutes. 0 = no limit.
  final int screenLimit;

  /// Steps to reach each day. 0 = no goal.
  final int stepGoal;

  /// Minutes of sleep to get each night. 0 = no goal.
  final int sleepGoal;

  /// Minute of the day to put the phone down, for the reminder. -1 = none.
  final int bedtime;

  /// Categories the user chose, by lower-case app name.
  final Map<String, AppCategory> categories;

  const Settings({
    this.theme = ThemeMode.system,
    this.screenLimit = 0,
    this.stepGoal = 8000,
    this.sleepGoal = 480,
    this.bedtime = -1,
    this.categories = const {},
  });

  int get screenLimitMs => screenLimit * 60000;

  Settings copyWith({
    ThemeMode? theme,
    int? screenLimit,
    int? stepGoal,
    int? sleepGoal,
    int? bedtime,
    Map<String, AppCategory>? categories,
  }) => Settings(
    theme: theme ?? this.theme,
    screenLimit: screenLimit ?? this.screenLimit,
    stepGoal: stepGoal ?? this.stepGoal,
    sleepGoal: sleepGoal ?? this.sleepGoal,
    bedtime: bedtime ?? this.bedtime,
    categories: categories ?? this.categories,
  );
}

class SettingsNotifier extends Notifier<Settings> {
  static const _theme = 'theme_mode';
  // These two are also read by Alerts.kt, which sends the notifications.
  static const _bedtime = 'bedtime';
  static const _screenLimit = 'daily_screen_time_goal';
  static const _stepGoal = 'step_goal';
  static const _sleepGoal = 'sleep_goal';
  static const _categories = 'app_categories';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  Settings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final categories = _readCategories(prefs.getString(_categories));
    AppCategoryExtension.overrides = categories;
    return Settings(
      theme:
          ThemeMode.values.asNameMap()[prefs.getString(_theme)] ??
          ThemeMode.system,
      screenLimit: prefs.getInt(_screenLimit) ?? 0,
      stepGoal: prefs.getInt(_stepGoal) ?? 8000,
      sleepGoal: prefs.getInt(_sleepGoal) ?? 480,
      bedtime: prefs.getInt(_bedtime) ?? -1,
      categories: categories,
    );
  }

  static Map<String, AppCategory> _readCategories(String? json) {
    if (json == null) return const {};
    try {
      final names = AppCategory.values.asNameMap();
      return {
        for (final e in (jsonDecode(json) as Map<String, dynamic>).entries)
          e.key: ?names[e.value],
      };
    } on FormatException {
      return const {};
    }
  }

  void setTheme(ThemeMode theme) {
    state = state.copyWith(theme: theme);
    _prefs.setString(_theme, theme.name);
  }

  void setScreenLimit(int minutes) {
    state = state.copyWith(screenLimit: minutes);
    _prefs.setInt(_screenLimit, minutes);
  }

  void setStepGoal(int steps) {
    state = state.copyWith(stepGoal: steps);
    _prefs.setInt(_stepGoal, steps);
  }

  void setSleepGoal(int minutes) {
    state = state.copyWith(sleepGoal: minutes);
    _prefs.setInt(_sleepGoal, minutes);
  }

  void setBedtime(int minute) {
    state = state.copyWith(bedtime: minute);
    _prefs.setInt(_bedtime, minute);
  }

  /// Files [app] under [category] everywhere, past days included. Null goes
  /// back to the automatic choice.
  void setCategory(String app, AppCategory? category) {
    final key = app.trim().toLowerCase();
    final next = {...state.categories}..remove(key);
    if (category != null) next[key] = category;
    AppCategoryExtension.overrides = next;
    state = state.copyWith(categories: next);
    _prefs.setString(
      _categories,
      jsonEncode({for (final e in next.entries) e.key: e.value.name}),
    );
    ref.read(usageRevisionProvider.notifier).state++;
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, Settings>(
  SettingsNotifier.new,
);
