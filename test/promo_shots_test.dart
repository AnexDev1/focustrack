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
import 'package:focustrack/app/app_icon.dart';
import 'package:focustrack/database/app_usage_database.dart';
import 'package:focustrack/design/art.dart';
import 'package:focustrack/main.dart';
import 'package:focustrack/models/block_rule.dart';
import 'package:focustrack/models/health_day.dart';
import 'package:focustrack/providers/app_usage_provider.dart';
import 'package:focustrack/providers/database_provider.dart';
import 'package:focustrack/providers/settings_provider.dart';
import 'package:focustrack/providers/usage_views.dart';
import 'package:focustrack/services/app_usage_service.dart';
import 'package:focustrack/services/phone_link.dart';
import 'package:focustrack/services/sync_controller.dart';
import 'package:focustrack/services/tracking_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

/// Pictures of the app for the website, stores and video. Everything in them
/// is made up, down to the apps. Writes nothing unless PROMO is a folder.
final _out = Platform.environment['PROMO'];

final _now = DateTime(2026, 12, 22, 19, 24);

/// Made-up apps: name -> icon, colours, category.
const _apps = {
  'Code Studio': (Icons.code_rounded, 0xFF3FA2FF, 0xFF1D5FE0, 'development'),
  'Design Board': (Icons.brush_rounded, 0xFFFF9A6B, 0xFFF0532D, 'design'),
  'Browser': (Icons.public_rounded, 0xFF4BD3C6, 0xFF1391A5, 'browser'),
  'Chat': (Icons.chat_bubble_rounded, 0xFF5BD97F, 0xFF1FA04C, 'communication'),
  'Mail': (Icons.mail_rounded, 0xFF7DA2FF, 0xFF3F5BE4, 'communication'),
  'Notes': (Icons.edit_note_rounded, 0xFFFFD25E, 0xFFF29A1C, 'productivity'),
  'Video': (Icons.play_arrow_rounded, 0xFFFF6F7D, 0xFFD91F45, 'entertainment'),
  'Music': (Icons.music_note_rounded, 0xFFC58BFF, 0xFF7B3FE0, 'entertainment'),
  'Photo Feed': (Icons.camera_alt_rounded, 0xFFFF7EB6, 0xFFB62BC4, 'social'),
  'Puzzle': (Icons.extension_rounded, 0xFF8C93FF, 0xFF4B3FD1, 'gaming'),
};

Future<ui.Image> _icon(IconData glyph, int from, int to) async {
  const size = 144.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final box = const Offset(4, 4) & const Size(size - 8, size - 8);
  canvas.drawRRect(
    RRect.fromRectAndRadius(box, const Radius.circular(34)),
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(from), Color(to)],
      ).createShader(box),
  );
  final text = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: String.fromCharCode(glyph.codePoint),
      style: TextStyle(
        fontFamily: glyph.fontFamily,
        fontSize: 88,
        color: Colors.white,
      ),
    ),
  )..layout();
  text.paint(canvas, Offset((size - text.width) / 2, (size - text.height) / 2));
  return recorder.endRecording().toImage(size.toInt(), size.toInt());
}

Future<void> _loadFonts() async {
  Future<ByteData> file(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());
  for (final family in ['Segoe UI Variable', 'Roboto']) {
    final loader = FontLoader(family);
    for (final f in ['segoeui.ttf', 'seguisb.ttf', 'segoeuib.ttf']) {
      loader.addFont(file('C:\\Windows\\Fonts\\$f'));
    }
    await loader.load();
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

Future<void> _seed(AppUsageDatabase db) async {
  final random = Random(11);
  final rows = <AppUsageSessionsCompanion>[];
  void add(String app, DateTime at, num minutes, String source) {
    final length = Duration(seconds: (minutes * 60).round());
    if (at.add(length).isAfter(_now)) return;
    rows.add(
      AppUsageSessionsCompanion.insert(
        appName: app,
        startTime: at,
        endTime: Value(at.add(length)),
        durationMs: length.inMilliseconds,
        source: Value(source),
      ),
    );
  }

  for (var ago = 0; ago < 30; ago++) {
    final day = DateTime(_now.year, _now.month, _now.day - ago);
    DateTime at(num minute) =>
        day.add(Duration(seconds: (minute * 60).round()));
    double vary(double x) => x * (0.75 + random.nextDouble() * 0.5);
    final rest = day.weekday >= 6;
    if (!rest) {
      for (final (app, minute, length) in [
        ('Mail', 545, 14.0),
        ('Code Studio', 562, 58.0),
        ('Chat', 622, 6.0),
        ('Browser', 631, 17.0),
        ('Code Studio', 652, 47.0),
        ('Notes', 704, 12.0),
        ('Design Board', 780, 44.0),
        ('Chat', 831, 5.0),
        ('Code Studio', 842, 52.0),
        ('Browser', 900, 14.0),
        ('Music', 918, 4.0),
        ('Design Board', 928, 31.0),
        ('Mail', 965, 8.0),
      ]) {
        add(app, at(minute + random.nextInt(4)), vary(length), 'desktop');
      }
    } else {
      add('Browser', at(640), vary(30), 'desktop');
      add('Puzzle', at(900), vary(48), 'desktop');
    }
    for (final (app, minute, length) in [
      ('Mail', 426, 3.0),
      ('Music', 462, 9.0),
      ('Photo Feed', 525, 7.0),
      ('Chat', 610, 4.0),
      ('Chat', 751, 8.0),
      ('Video', 763, 16.0),
      ('Photo Feed', 905, 9.0),
      ('Browser', 1025, 11.0),
      ('Chat', 1062, 9.0),
      ('Video', 1090, 26.0),
      ('Photo Feed', 1128, 14.0),
      ('Chat', 1215, 10.0),
      ('Video', 1290, 34.0),
      ('Photo Feed', 1338, 12.0),
    ]) {
      add(
        app,
        at(minute + random.nextInt(9)),
        vary(length) * (rest ? 1.5 : 1),
        'mobile',
      );
    }
    if (ago == 0) add('Chat', at(192), 2, 'mobile');
  }
  await db.insertMobileSessions(rows);

  const steps = [8246, 9130, 6420, 10380, 7615, 5240, 8890, 7300];
  for (var ago = 0; ago < 8; ago++) {
    await db.saveHealthDay(
      HealthDay(
        day: DateTime(_now.year, _now.month, _now.day - ago),
        stepsByMinute: {
          for (var m = 455; m < 483; m++) m: 98 + random.nextInt(20),
          for (var m = 735; m < 751; m++) m: 92 + random.nextInt(20),
          for (var m = 1030; m < 1056; m++) m: 96 + random.nextInt(22),
          for (var m = 540; m < 1140; m += 11) m: random.nextInt(34),
        },
        steps: steps[ago],
        distanceMeters: steps[ago] * 0.74,
        activeCalories: steps[ago] / 27,
        heartAverage: 71,
        heartMin: 51,
        heartMax: 128,
        heartResting: 57,
        hrv: 46,
        oxygen: 98,
        floors: 9,
        totalCalories: 2210,
        breathing: 14.2,
        heartByHour: {
          for (var h = 0; h < 19; h++)
            h: (
              51 + (h - 4).abs(),
              62 + (h - 4).abs() * 3 + (h == 7 || h == 17 ? 38 : 0),
            ),
        },
        sources: const ['Health Connect'],
      ),
    );
  }
}

class _Linked extends PhoneSyncController {
  @override
  PhoneSyncState build() => PhoneSyncState(
    running: true,
    code: 'FOCUS234',
    phone: PhoneNow(
      device: 'My phone',
      screenOn: true,
      app: 'Music',
      since: DateTime.now().subtract(const Duration(minutes: 4, seconds: 12)),
    ),
  );
}

void main() {
  testWidgets('illustrations', (tester) async {
    debugDisableShadows = false;
    tester.view
      ..physicalSize = const Size(140, 140)
      ..devicePixelRatio = 1;
    for (final kind in ArtKind.values) {
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: Center(child: Art(kind, size: 116)),
        ),
      );
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 6);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '$_out/art-${kind.name}.png',
        ).writeAsBytes(png!.buffer.asUint8List());
      });
    }
    await tester.runAsync(() async {
      await _loadFonts();
      for (final MapEntry(:key, value: (glyph, from, to, _)) in _apps.entries) {
        final image = await _icon(glyph, from, to);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        final name = key.toLowerCase().replaceAll(' ', '-');
        await File(
          '$_out/app-$name.png',
        ).writeAsBytes(png!.buffer.asUint8List());
      }
    });
    tester.view.reset();
    debugDisableShadows = true;
  }, skip: _out == null);

  testWidgets('promo pictures', (tester) async {
    debugDisableShadows = false;
    await tester.runAsync(_loadFonts);
    final icons = <String, ui.Image>{};
    await tester.runAsync(() async {
      for (final MapEntry(:key, value: (glyph, from, to, _)) in _apps.entries) {
        icons[key] = await _icon(glyph, from, to);
      }
    });

    for (final (name, size, ratio, android) in [
      ('phone', const Size(390, 844), 2.6, true),
      ('pc', const Size(1360, 850), 2.0, false),
    ]) {
      for (final theme in [ThemeMode.light, ThemeMode.dark]) {
        for (final locked in [true]) {
          tester.view
            ..physicalSize = size
            ..devicePixelRatio = 1
            ..padding = android
                ? const FakeViewPadding(top: 38, bottom: 14)
                : FakeViewPadding.zero;
          SharedPreferences.setMockInitialValues({
            'theme_mode': theme.name,
            'onboarded': true,
            'app_categories': jsonEncode({
              for (final e in _apps.entries) e.key.toLowerCase(): e.value.$4,
            }),
            'blocker': jsonEncode({
              'rules': const [
                BlockRule(id: 'puzzle', name: 'Puzzle'),
                BlockRule(
                  id: 'photo feed',
                  name: 'Photo Feed',
                  when: BlockWhen.limit,
                  limitMinutes: 45,
                ),
                BlockRule(
                  id: 'video',
                  name: 'Video',
                  when: BlockWhen.limit,
                  limitMinutes: 90,
                ),
              ],
              'allowed': {},
              'lock': locked
                  ? {'friend': 'Sam', 'salt': '', 'hash': '', 'rounds': 1}
                  : null,
              'misses': 0,
            }),
          });
          final prefs = await SharedPreferences.getInstance();
          final messenger = tester.binding.defaultBinaryMessenger;
          messenger.setMockMethodCallHandler(
            const MethodChannel('com.focustrack/usage_stats'),
            (call) async => switch (call.method) {
              'getInstalledApps' || 'getUsageStats' || 'usageWeeks' => [],
              'usageDay' || 'healthDay' => null,
              'healthStatus' => 'ready',
              'syncStatus' => {'state': 'connected', 'pc': 'My PC'},
              'hasUsagePermission' => true,
              _ => false,
            },
          );
          messenger.setMockMethodCallHandler(
            const MethodChannel('com.focustrack/blocker'),
            (call) async => switch (call.method) {
              'protection' => {'watching': true, 'admin': true},
              'launchableApps' => {
                for (final n in _apps.keys) n.toLowerCase(): n,
              },
              _ => null,
            },
          );
          final db = memoryDatabase();
          await tester.runAsync(() => _seed(db));
          await tester.pumpWidget(
            RepaintBoundary(
              child: ProviderScope(
                key: UniqueKey(),
                overrides: [
                  sharedPreferencesProvider.overrideWithValue(prefs),
                  databaseInitializerProvider.overrideWith((ref) async => db),
                  appUsageServiceProvider.overrideWithValue(null),
                  clockProvider.overrideWithValue(() => _now),
                  isAndroidProvider.overrideWithValue(android),
                  appIconProvider.overrideWith((ref, app) => icons[app]),
                  phoneSyncProvider.overrideWith(_Linked.new),
                ],
                child: const FocusTrackApp(),
              ),
            ),
          );
          final app = ProviderScope.containerOf(
            tester.element(find.byType(Scaffold).first),
          );
          app
              .read(appUsageNotifierProvider.notifier)
              .update(
                TrackingSnapshot(
                  TrackingStatus.active,
                  app: 'Code Studio',
                  since: DateTime.now().subtract(const Duration(minutes: 24)),
                ),
              );
          Future<void> settle() async {
            for (var i = 0; i < 7; i++) {
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 15)),
              );
              await tester.pump(const Duration(milliseconds: 200));
            }
          }

          Future<void> shoot(String what) async {
            expect(tester.takeException(), isNull, reason: what);
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byType(RepaintBoundary).first,
            );
            await tester.runAsync(() async {
              final image = await boundary.toImage(pixelRatio: ratio);
              final png = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File(
                '$_out/$name-${theme.name}-$what.png',
              ).writeAsBytes(png!.buffer.asUint8List());
              image.dispose();
            });
          }

          await tester.runAsync(
            () => precacheImage(
              const AssetImage('assets/logo.png'),
              tester.element(find.byType(Scaffold).first),
            ),
          );
          for (final tab in AppTab.values) {
            app.read(tabProvider.notifier).state = tab;
            await settle();
            await shoot(tab.name);
          }
          app.read(tabProvider.notifier).state = AppTab.today;
          for (final topic in Topic.values) {
            app.read(topicProvider.notifier).state = topic;
            await settle();
            await shoot(topic.name);
          }
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 1));
        }
      }
    }
    tester.view.reset();
    debugDisableShadows = true;
  }, skip: _out == null);
}
