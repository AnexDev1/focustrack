import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/database/app_usage_database.dart';
import 'package:focustrack/services/background.dart';
import 'package:focustrack/services/icon_store.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:drift/native.dart';
import 'dart:io';

// Provider for the database
final databaseProvider = Provider<AppUsageDatabase>((ref) {
  throw UnimplementedError('Database provider not initialized');
});

Future<Directory> resolveDatabaseDirectory() async {
  final candidates = <Future<Directory> Function()>[
    () => getApplicationSupportDirectory(),
    () => getApplicationDocumentsDirectory(),
  ];

  for (final candidate in candidates) {
    try {
      final baseDir = await candidate();
      final appDir = Directory(p.join(baseDir.path, 'FocusTrack'));
      if (!await appDir.exists()) {
        await appDir.create(recursive: true);
      }
      return appDir;
    } catch (_) {
      // Try the next writable location.
    }
  }

  if (Platform.isWindows) {
    final appData = Platform.environment['APPDATA'];
    if (appData != null && appData.isNotEmpty) {
      final appDir = Directory(p.join(appData, 'FocusTrack'));
      if (!await appDir.exists()) {
        await appDir.create(recursive: true);
      }
      return appDir;
    }
  }

  final fallbackDir = Directory(
    p.join(Directory.systemTemp.path, 'FocusTrack'),
  );
  if (!await fallbackDir.exists()) {
    await fallbackDir.create(recursive: true);
  }
  return fallbackDir;
}

/// Icons of the paired device's apps.
final iconStoreProvider = FutureProvider<IconStore>((ref) async {
  final folder = await resolveDatabaseDirectory();
  return IconStore(Directory(p.join(folder.path, 'icons')));
});

/// Goes up when icons from the paired device arrive.
final iconRevisionProvider = StateProvider<int>((ref) => 0);

// Future provider to initialize the database
final databaseInitializerProvider = FutureProvider<AppUsageDatabase>((
  ref,
) async {
  final appDir = await resolveDatabaseDirectory();
  final file = File(p.join(appDir.path, 'app_usage.db'));
  final database = AppUsageDatabase(
    // Off the UI thread, so saving and loading never drop a frame.
    useIsolates
        ? NativeDatabase.createInBackground(file)
        : NativeDatabase(file),
  );
  return database;
});
