import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focustrack/app/app_details.dart';
import 'package:focustrack/app/health_screen.dart';
import 'package:focustrack/app/topic_screen.dart';
import 'package:focustrack/database/app_usage_database.dart';
import 'package:focustrack/main.dart';
import 'package:focustrack/models/block_rule.dart';
import 'package:focustrack/models/health_day.dart';
import 'package:focustrack/providers/app_usage_provider.dart';
import 'package:focustrack/providers/blocker_provider.dart';
import 'package:focustrack/providers/database_provider.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/app_usage_service.dart';
import 'package:focustrack/services/desktop_blocker.dart';
import 'package:focustrack/services/tracking_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

/// Draws every screen with made-up data and fails on overflow or exceptions.
/// Set SCREENSHOTS to a folder to also save what they look like.
final _shots = Platform.environment['SCREENSHOTS'];

Future<void> _loadFonts() async {
  Future<ByteData> file(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());
  const fonts = r'C:\Windows\Fonts';
  if (File('$fonts\\segoeui.ttf').existsSync()) {
    for (final family in ['Segoe UI Variable', 'Roboto']) {
      await (FontLoader(family)
            ..addFont(file('$fonts\\segoeui.ttf'))
            ..addFont(file('$fonts\\seguisb.ttf')))
          .load();
    }
  }
  final manifest =
      jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final font in manifest) {
    final loader = FontLoader(font['family'] as String);
    for (final f in font['fonts'] as List) {
      loader.addFont(rootBundle.load(f['asset'] as String));
    }
    await loader.load();
  }
}

/// A Tuesday afternoon.
final _now = DateTime(2026, 12, 22, 16, 40);

/// Four weeks of believable days, on both devices, ending now.
Future<void> _seed(AppUsageDatabase db) async {
  final random = Random(7);
  final now = _now;
  const pc = [
    ('Visual Studio Code', 42),
    ('Google Chrome', 16),
    ('Visual Studio Code', 28),
    ('Telegram Desktop', 5),
    ('Figma', 24),
    ('Slack', 6),
    ('Notion', 12),
    ('YouTube', 18),
    ('File Explorer', 3),
    ('A program with a very long name that has to be cut off', 4),
  ];
  const phone = [
    ('Instagram', 14),
    ('WhatsApp', 8),
    ('YouTube', 22),
    ('Chrome', 7),
    ('Google Calendar', 4),
  ];
  final rows = <AppUsageSessionsCompanion>[];
  for (var ago = 0; ago < 40; ago++) {
    final day = DateTime(now.year, now.month, now.day - ago);
    if (day.weekday == DateTime.sunday) continue;
    for (final (source, apps) in [('desktop', pc), ('mobile', phone)]) {
      var t = ago == 0
          ? day.add(const Duration(hours: 8, minutes: 12))
          : day.add(Duration(hours: 8, minutes: random.nextInt(50)));
      final end = ago == 0
          ? now
          : day.add(Duration(hours: 17 + random.nextInt(4)));
      while (t.isBefore(end)) {
        final (app, about) = apps[random.nextInt(apps.length)];
        var length = Duration(seconds: 20 + random.nextInt(about * 100));
        if (t.add(length).isAfter(end)) length = end.difference(t);
        rows.add(
          AppUsageSessionsCompanion.insert(
            appName: app,
            startTime: t,
            endTime: Value(t.add(length)),
            durationMs: length.inMilliseconds,
            source: Value(source),
          ),
        );
        t = t.add(length);
        if (random.nextInt(source == 'mobile' ? 2 : 6) == 0) {
          t = t.add(Duration(minutes: 5 + random.nextInt(50)));
        }
      }
    }
  }
  // Evenings and nights on the phone, for Health.
  final midnight = DateTime(now.year, now.month, now.day);
  for (final (app, minute, length) in [
    ('YouTube', -75, 48),
    ('Instagram', 3 * 60 + 12, 4),
    ('Google Calendar', 7 * 60 + 4, 6),
  ]) {
    final start = midnight.add(Duration(minutes: minute));
    rows.add(
      AppUsageSessionsCompanion.insert(
        appName: app,
        startTime: start,
        endTime: Value(start.add(Duration(minutes: length))),
        durationMs: length * 60000,
        source: const Value('mobile'),
      ),
    );
  }
  await db.insertMobileSessions(rows);
  await db.saveHealthDay(
    HealthDay(
      day: midnight,
      stepsByMinute: {
        for (var m = 455; m < 479; m++) m: 96 + random.nextInt(20),
        for (var m = 740; m < 752; m++) m: 90 + random.nextInt(20),
        for (var m = 540; m < 960; m += 13) m: random.nextInt(40),
      },
      steps: 6284,
      distanceMeters: 4630,
      activeCalories: 212,
      heartAverage: 74,
      heartMin: 52,
      heartMax: 131,
      heartResting: 58,
      hrv: 43,
      oxygen: 97,
      floors: 6,
      totalCalories: 2140,
      breathing: 14.6,
      weightKg: 72.4,
      vo2max: 41.2,
      systolic: 118,
      diastolic: 76,
      heartByHour: {
        for (var h = 0; h < 16; h++)
          h: (
            52 + (h - 4).abs() * 2,
            64 + (h - 4).abs() * 4 + (h == 7 ? 45 : 0),
          ),
      },
      sources: const ['Samsung Health'],
    ),
  );
}

const _rules = [
  BlockRule(id: 'youtube', name: 'YouTube'),
  BlockRule(
    id: 'telegram desktop',
    name: 'Telegram Desktop',
    when: BlockWhen.limit,
    limitMinutes: 45,
  ),
  BlockRule(
    id: 'slack',
    name: 'Slack',
    when: BlockWhen.hours,
    from: 18 * 60,
    to: 8 * 60,
    days: {1, 2, 3, 4, 5},
  ),
];

void main() {
  setUpAll(_loadFonts);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<ProviderContainer> open(
    WidgetTester tester, {
    required Size size,
    required ThemeMode theme,
    bool android = false,
    bool seeded = true,
    double textScale = 1,
    bool onboarded = true,
    List<BlockRule> rules = _rules,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({
      'theme_mode': theme.name,
      'onboarded': onboarded,
      if (size.width < 600) 'daily_screen_time_goal': 300,
      'blocker': jsonEncode({
        'rules': seeded ? rules : [],
        'allowed': {},
        'lock': null,
        'misses': 0,
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    // The phone's permission calls go through this channel.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.focustrack/usage_stats'),
      (call) async => switch (call.method) {
        'getInstalledApps' || 'getUsageStats' => [],
        'usageDay' || 'healthDay' => null,
        // As when Android runs an older build than the screens.
        'usageWeeks' => throw MissingPluginException(),
        'healthStatus' => seeded ? 'ready' : 'none',
        'syncStatus' => {
          'state': 'connected',
          'pc': 'HOME-PC',
          'pcStatus': 'active',
          'pcApp': 'Visual Studio Code',
          'pcSince': DateTime.now()
              .subtract(const Duration(minutes: 12))
              .millisecondsSinceEpoch,
          'pcUntil': DateTime.now().millisecondsSinceEpoch,
        },
        'hasUsagePermission' => seeded,
        _ => false,
      },
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.focustrack/blocker'),
      (call) async => switch (call.method) {
        'protection' => {'watching': seeded, 'admin': false},
        'launchableApps' => {
          for (final n in ['Instagram', 'WhatsApp', 'Chrome']) n: n,
          for (final r in _rules) r.id: r.name,
        },
        _ => null,
      },
    );
    final db = memoryDatabase();
    if (seeded && onboarded) await tester.runAsync(() => _seed(db));

    await tester.pumpWidget(
      RepaintBoundary(
        child: ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseInitializerProvider.overrideWith((ref) async => db),
            appUsageServiceProvider.overrideWithValue(null),
            clockProvider.overrideWithValue(() => _now),
            isAndroidProvider.overrideWithValue(android),
          ],
          child: const FocusTrackApp(),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    container
        .read(appUsageNotifierProvider.notifier)
        .update(
          TrackingSnapshot(
            TrackingStatus.active,
            app: 'Visual Studio Code',
            since: DateTime.now().subtract(const Duration(minutes: 12)),
          ),
        );
    await tester.runAsync(
      () => precacheImage(
        const AssetImage('assets/logo.png'),
        tester.element(find.byType(Scaffold).first),
      ),
    );
    await settle(tester);
    return container;
  }

  Future<void> shoot(WidgetTester tester, String name) async {
    expect(tester.takeException(), isNull, reason: name);
    if (_shots == null) return;
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary).first,
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$_shots/$name.png').writeAsBytes(png!.buffer.asUint8List());
    });
  }

  /// Timers and providers must be gone before the test ends.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    for (final (name, size, android) in [
      ('pc', const Size(1280, 860), false),
      ('small-window', const Size(760, 640), false),
      ('phone', const Size(390, 844), true),
    ]) {
      testWidgets('$name in ${theme.name}', (tester) async {
        final app = await open(
          tester,
          size: size,
          theme: theme,
          android: android,
        );
        for (final tab in AppTab.values) {
          app.read(tabProvider.notifier).state = tab;
          await settle(tester);
          await shoot(tester, '$name-${theme.name}-${tab.name}');
        }
        app.read(tabProvider.notifier).state = AppTab.today;
        for (final topic in Topic.values) {
          app.read(topicProvider.notifier).state = topic;
          await settle(tester);
          await shoot(tester, '$name-${theme.name}-${topic.name}');
        }
        await close(tester);
      });
    }
  }

  testWidgets('a narrow phone with large text still fits', (tester) async {
    final app = await open(
      tester,
      size: const Size(340, 700),
      theme: ThemeMode.light,
      android: true,
      textScale: 1.4,
    );
    for (final tab in AppTab.values) {
      app.read(tabProvider.notifier).state = tab;
      await settle(tester);
      await shoot(tester, 'large-text-${tab.name}');
    }
    for (final topic in Topic.values) {
      app.read(topicProvider.notifier).state = topic;
      await settle(tester);
      await shoot(tester, 'large-text-${topic.name}');
    }
    await close(tester);
  });

  testWidgets('a new phone explains the permission it needs', (tester) async {
    await open(
      tester,
      size: const Size(390, 844),
      theme: ThemeMode.dark,
      android: true,
      seeded: false,
    );
    expect(find.text('Turn on usage access'), findsOneWidget);
    expect(
      find.text('Your day fills in here as you use your apps.'),
      findsOneWidget,
    );
    await shoot(tester, 'phone-empty');
    await close(tester);
  });

  for (final (name, size, android) in [
    ('pc', const Size(1280, 860), false),
    ('phone', const Size(390, 844), true),
  ]) {
    testWidgets('onboarding on a new $name', (tester) async {
      final app = await open(
        tester,
        size: size,
        theme: ThemeMode.light,
        android: android,
        onboarded: false,
      );
      expect(find.text('See where your time goes'), findsOneWidget);
      await shoot(tester, 'onboarding-$name-0');
      await tester.tap(find.text('Get started'));
      for (var i = 1; ; i++) {
        await settle(tester);
        await shoot(tester, 'onboarding-$name-$i');
        if (find.text('Finish').evaluate().isNotEmpty) break;
        await tester.tap(find.text('Continue'));
      }
      await tester.tap(find.text('Finish'));
      await settle(tester);
      expect(find.text('Today'), findsWidgets);
      expect(app.read(sharedPreferencesProvider).getBool('onboarded'), isTrue);
      await close(tester);
    });
  }

  testWidgets('changing a category updates the app everywhere', (tester) async {
    final app = await open(
      tester,
      size: const Size(1280, 860),
      theme: ThemeMode.light,
    );
    app.read(tabProvider.notifier).state = AppTab.apps;
    await settle(tester);
    await tester.tap(find.text('YouTube').first);
    await settle(tester);
    expect(find.text('Counts as Leisure, past days included'), findsOneWidget);
    await shoot(tester, 'pc-app-details');
    await tester.ensureVisible(find.text('Category'));
    await settle(tester);
    await tester.tap(find.text('Category'));
    await settle(tester);
    await shoot(tester, 'pc-category-picker');
    await tester.tap(find.text('Work').last);
    await settle(tester);
    expect(find.text('Counts as Work, past days included'), findsOneWidget);
    await close(tester);
  });

  testWidgets('an app shows the day that is chosen', (tester) async {
    final app = await open(
      tester,
      size: const Size(390, 844),
      theme: ThemeMode.light,
      android: true,
    );
    app.read(tabProvider.notifier).state = AppTab.apps;
    await settle(tester);
    await tester.tap(find.text('Instagram').first);
    await settle(tester);
    await shoot(tester, 'phone-app-details');
    final details = find.byType(AppDetails);
    Finder inside(Pattern text) =>
        find.descendant(of: details, matching: find.textContaining(text));
    expect(inside('Today'), findsOneWidget);
    expect(inside('Each time you opened it'), findsOneWidget);
    // The seeded Sunday has no use at all.
    await tester.tap(find.descendant(of: details, matching: find.text('20')));
    await settle(tester);
    expect(inside('Not used on this day.'), findsOneWidget);
    expect(inside('Each time you opened it'), findsNothing);
    await tester.tap(find.descendant(of: details, matching: find.text('21')));
    await settle(tester);
    expect(inside('Opened'), findsOneWidget);
    await shoot(tester, 'phone-app-details-monday');
    await close(tester);
  });

  testWidgets('the health week shows the number that is chosen', (
    tester,
  ) async {
    final app = await open(
      tester,
      size: const Size(1280, 860),
      theme: ThemeMode.light,
    );
    app.read(tabProvider.notifier).state = AppTab.health;
    await settle(tester);
    final week = find.byType(HealthWeek);
    Finder inside(String text) =>
        find.descendant(of: week, matching: find.text(text));
    expect(inside('7h 27m'), findsOneWidget);
    await tester.tap(inside('Steps'));
    await settle(tester);
    expect(inside('6,284 steps'), findsOneWidget);
    await tester.tap(inside('Pick-ups'));
    await settle(tester);
    expect(inside('13 times'), findsOneWidget);
    // A day with nothing recorded keeps the week and the chosen tab.
    await tester.tap(inside('Sun'));
    await settle(tester);
    expect(find.text('Nothing for this day'), findsOneWidget);
    expect(inside('No phone use recorded'), findsOneWidget);
    await tester.tap(inside('Tue'));
    await settle(tester);
    expect(inside('13 times'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a tile on Today opens its page and back returns', (
    tester,
  ) async {
    final app = await open(
      tester,
      size: const Size(390, 844),
      theme: ThemeMode.light,
      android: true,
    );
    await tester.tap(find.text('Sleep'));
    await settle(tester);
    expect(find.byType(TopicScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(TopicScreen), findsNothing);
    expect(app.read(tabProvider), AppTab.today);
    await tester.drag(find.byType(ListView).first, const Offset(0, -900));
    await settle(tester);
    await shoot(tester, 'phone-today-lower');
    await close(tester);
  });

  testWidgets('a phone shows the PC live and opens its day', (tester) async {
    final app = await open(
      tester,
      size: const Size(390, 844),
      theme: ThemeMode.dark,
      android: true,
    );
    final card = find.text('HOME-PC');
    await tester.ensureVisible(card);
    await settle(tester);
    await shoot(tester, 'phone-pc-card');
    await tester.tap(card);
    await settle(tester);
    expect(app.read(deviceProvider), 'desktop');
    expect(card, findsNothing);
    await shoot(tester, 'phone-pc-today');
    app.read(tabProvider.notifier).state = AppTab.apps;
    await settle(tester);
    expect(find.text('Figma'), findsWidgets);
    await shoot(tester, 'phone-pc-apps');
    await close(tester);
  });

  testWidgets('pointing at an hour names its apps', (tester) async {
    await open(tester, size: const Size(1280, 860), theme: ThemeMode.light);
    final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(
      tester.getCenter(find.bySemanticsLabel(RegExp('^4 PM to 5 PM: '))),
    );
    await settle(tester);
    expect(find.text('Point at an hour to see its apps'), findsNothing);
    await shoot(tester, 'pc-hour');
    await mouse.removePointer();
    await close(tester);
  });

  testWidgets('a friend locks the blocker and only they undo it', (
    tester,
  ) async {
    final app = await open(
      tester,
      size: const Size(1280, 860),
      theme: ThemeMode.light,
      rules: const [],
    );
    app.read(tabProvider.notifier).state = AppTab.blocker;
    await settle(tester);
    await shoot(tester, 'pc-blocker-empty');

    await tester.tap(find.text('Block apps'));
    await settle(tester);
    await tester.tap(find.text('YouTube'));
    await settle(tester);
    await shoot(tester, 'pc-app-picker');
    await tester.tap(find.text('Next'));
    await settle(tester);
    await tester.tap(find.text('Set hours'));
    await settle(tester);
    await shoot(tester, 'pc-rule-hours');
    await tester.tap(find.text('Daily limit'));
    await settle(tester);
    await tester.tap(find.text('30m'));
    await settle(tester);
    await shoot(tester, 'pc-rule-limit');
    await tester.tap(find.text('Block').last);
    await settle(tester);
    expect(app.read(blockerProvider).rules.single.limitMinutes, 30);

    Future<void> hash() async {
      // Hashing runs in another isolate, in real time.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 2)),
      );
      await settle(tester);
    }

    await tester.tap(find.text('Lock with a friend'));
    await settle(tester);
    await shoot(tester, 'pc-lock-intro');
    await tester.tap(find.text("I'm the friend"));
    await settle(tester);
    await tester.enterText(find.byType(TextField).at(0), 'Sam');
    await tester.enterText(find.byType(TextField).at(1), 'open sesame');
    await tester.enterText(find.byType(TextField).at(2), 'open sesam');
    await tester.tap(find.text('Turn on the lock'));
    await settle(tester);
    expect(find.text("The two passwords don't match."), findsOneWidget);
    await shoot(tester, 'pc-lock-password');
    await tester.enterText(find.byType(TextField).at(2), 'open sesame');
    await tester.tap(find.text('Turn on the lock'));
    await settle(tester);
    await hash();
    expect(find.text('Locked by Sam'), findsOneWidget);
    await shoot(tester, 'pc-blocker-locked');

    // Unblocking asks for the password, and a wrong one changes nothing.
    await tester.tap(find.text('YouTube'));
    await settle(tester);
    await tester.tap(find.text('Unblock'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'a guess');
    await tester.tap(find.text('Unlock'));
    await settle(tester);
    await hash();
    expect(find.text("That isn't the password."), findsOneWidget);
    await shoot(tester, 'pc-password-wrong');
    expect(app.read(blockerProvider).rules, hasLength(1));
    await tester.enterText(find.byType(TextField), 'open sesame');
    await tester.tap(find.text('Unlock'));
    await settle(tester);
    await hash();
    expect(app.read(blockerProvider).rules, isEmpty);
    await close(tester);
  });

  testWidgets('a blocked app is replaced by the notice', (tester) async {
    final app = await open(
      tester,
      size: const Size(1280, 860),
      theme: ThemeMode.dark,
    );
    app.read(blockNoticeProvider.notifier).state = _rules.first;
    await settle(tester);
    expect(find.text('YouTube is blocked'), findsOneWidget);
    await shoot(tester, 'pc-block-notice');
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.text('YouTube is blocked'), findsNothing);
    await close(tester);
  });
}
