import 'dart:ffi';

import 'package:drift/native.dart';
import 'package:focustrack/database/app_usage_database.dart';
import 'package:focustrack/services/window_tracker.dart';
import 'package:sqlite3/open.dart';

AppUsageDatabase memoryDatabase() {
  // Plugins aren't bundled under `flutter test`; use the SQLite in Windows.
  open.overrideFor(
    OperatingSystem.windows,
    () => DynamicLibrary.open('winsqlite3.dll'),
  );
  return AppUsageDatabase(NativeDatabase.memory());
}

class FakeTracker implements WindowTracker {
  Duration idle = Duration.zero;
  bool playing = false;
  WindowInfo? window = app('Code');

  static WindowInfo app(String name, {bool lock = false}) => WindowInfo(
    appName: name,
    executableName: name,
    windowTitle: name,
    processId: 1,
    isLockScreen: lock,
  );

  @override
  WindowInfo? getActiveWindow() => window;
  @override
  int getIdleTimeMs() => idle.inMilliseconds;
  @override
  bool isPlayingMedia(WindowInfo window) => playing;
}
