import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/app/onboarding.dart';
import 'package:focustrack/app/phone_settings.dart';
import 'package:focustrack/app/shell.dart';
import 'package:focustrack/design/theme.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/services/android_usage_service.dart';
import 'package:focustrack/services/home_widget_data_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  if (Platform.isAndroid) {
    HomeWidgetDataService.updateWidgetData();
    if (prefs.getBool(backgroundTrackingKey) ?? true) {
      AndroidUsageStatsService.startForegroundService();
    }
  }

  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const FocusTrackApp(),
    ),
  );
}

class FocusTrackApp extends ConsumerWidget {
  const FocusTrackApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final font = Platform.isWindows ? 'Segoe UI Variable' : null;
    return MaterialApp(
      title: 'FocusTrack',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light, fontFamily: font),
      darkTheme: buildTheme(Brightness.dark, fontFamily: font),
      themeMode: ref.watch(settingsProvider.select((s) => s.theme)),
      home: ref.watch(onboardedProvider)
          ? const AppShell()
          : const OnboardingScreen(),
    );
  }
}
