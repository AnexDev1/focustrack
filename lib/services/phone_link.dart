import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder, Uint8List;

import 'package:drift/drift.dart' hide Uint8List;
import 'package:focustrack/database/app_usage_database.dart';
import 'package:focustrack/models/health_day.dart';
import 'package:focustrack/services/icon_store.dart';
import 'package:focustrack/services/link_code.dart';
import 'package:focustrack/services/link_cipher.dart';
import 'package:focustrack/services/tracking_engine.dart';

/// What the phone is doing at this moment.
class PhoneNow {
  final String device;
  final bool screenOn;

  /// The app in front, if any.
  final String? app;

  /// When [app] was opened, by this PC's clock.
  final DateTime? since;
  const PhoneNow({
    required this.device,
    this.screenOn = false,
    this.app,
    this.since,
  });
}

/// Waits for a paired phone and keeps one connection to it open.
///
/// Each answer tells the phone what this PC is doing, and has this PC's own
/// day when the phone asked for one.
///
/// Both sides talk in lines of JSON over TCP. The phone finds this PC with a
/// UDP broadcast on the same port, so a new address after a router restart
/// needs nothing from the user. Once both have proved they know the pairing
/// code, everything is encrypted. See LiveSync.kt for the other end.
class PhoneLink {
  static const defaultPort = 8742;

  /// The phone says something at least every 30 seconds.
  static const silence = Duration(seconds: 75);

  /// A day of a busy phone is well under a megabyte.
  static const maxLine = 4 * 1024 * 1024;

  final AppUsageDatabase database;
  final LinkCode code;
  final int port;
  final void Function(PhoneNow? now) onPhone;
  final void Function() onSaved;
  final void Function()? onIcons;

  /// Where the phone's icons go, and this PC's own by app name.
  final IconStore? icons;
  final Future<Uint8List?> Function(String app)? iconOf;

  /// What this PC is doing, for the phone.
  final PcNow Function()? pcNow;

  PhoneLink({
    required this.database,
    required this.code,
    required this.onPhone,
    required this.onSaved,
    this.onIcons,
    this.pcNow,
    this.icons,
    this.iconOf,
    this.port = defaultPort,
  });

  ServerSocket? _server;
  RawDatagramSocket? _finder;

  /// The paired phone. A new connection replaces it, since a phone that lost
  /// Wi-Fi comes back before the old connection has timed out.
  Socket? _phone;
  final _open = <Socket>{};

  int get boundPort => _server!.port;

  Future<void> start() async {
    _server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    _server!.listen(
      (socket) => unawaited(_serve(socket)),
      onError: (Object _) {},
    );
    try {
      final finder = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        port,
      );
      _finder = finder;
      finder.listen((_) => _answer(finder), onError: (Object _) {});
    } on SocketException {
      // The phone can still connect by address.
    }
  }

  Future<void> stop() async {
    _finder?.close();
    _finder = null;
    await _server?.close();
    _server = null;
    _phone = null;
    for (final socket in _open.toList()) {
      socket.destroy();
    }
  }

  void _answer(RawDatagramSocket finder) {
    final packet = finder.receive();
    if (packet == null || packet.data.length > 200) return;
    final words = utf8.decode(packet.data, allowMalformed: true).split(' ');
    if (words.length != 2 || words[0] != 'focustrack-find') return;
    finder.send(
      utf8.encode('focustrack-here ${code.sign('find', words[1])}'),
      packet.address,
      packet.port,
    );
  }

  Future<void> _serve(Socket socket) async {
    // Strangers can connect, but not many at once.
    if (_open.length >= 8) return socket.destroy();
    _open.add(socket);
    unawaited(socket.done.catchError((Object _) {}));
    void sendPlain(Map<String, Object?> message) =>
        socket.write('${jsonEncode(message)}\n');

    final nonce = LinkCode.nonce();
    String? device;
    LinkCipher? cipher;
    // Phone apps whose icons are missing here, and those asked for already.
    final wanted = <String>{}, asked = <String>{};
    try {
      socket.setOption(SocketOption.tcpNoDelay, true);
      sendPlain({'app': 'focustrack', 'v': 1, 'nonce': nonce});
      final lines = _lines(
        socket,
        // Little is read from anyone who hasn't shown they know the code.
        () => device == null ? 4096 : maxLine,
      ).timeout(silence);
      await for (final line in lines) {
        if (device == null || cipher == null) {
          final message = jsonDecode(line) as Map<String, dynamic>;
          if (!code.verify('phone', nonce, message['proof'])) {
            sendPlain({'error': 'code'});
            await socket.flush();
            // Slows down anyone guessing.
            await Future<void>.delayed(const Duration(seconds: 1));
            break;
          }
          device = _short(message['device'], 'Phone');
          final previous = _phone;
          _phone = socket;
          previous?.destroy();
          onPhone(PhoneNow(device: device));
          final theirs = '${message['nonce']}';
          sendPlain({
            'ok': true,
            'proof': code.sign('pc', theirs),
            'pc': Platform.localHostname,
          });
          cipher = LinkCipher(
            receive: code.sessionKey('phone', nonce, theirs),
            send: code.sessionKey('pc', nonce, theirs),
          );
          final now = DateTime.now();
          wanted.addAll(
            await database.appNames(
              'mobile',
              DateTime(now.year, now.month, now.day - 27),
            ),
          );
          continue;
        }
        if (_phone != socket) break;
        final message =
            jsonDecode(await cipher.open(line)) as Map<String, dynamic>;
        await _receive(device, message);
        await _keepIcons(message['icons'], asked);
        if (message['day'] case {'sessions': final List sessions}) {
          wanted.addAll([for (final s in sessions) '${(s as Map)['app']}']);
        }
        if (message['app'] case final String app) wanted.add(app);
        final answer = jsonEncode({
          ...await _answerTo(message),
          if (_nextIcons(wanted, asked) case final names when names.isNotEmpty)
            'wantIcons': names,
        });
        socket.write('${await cipher.seal(answer)}\n');
      }
    } catch (_) {
      // Lost, silent or talking nonsense: the phone will connect again.
    } finally {
      _open.remove(socket);
      socket.destroy();
      if (_phone == socket) {
        _phone = null;
        onPhone(null);
      }
    }
  }

  Future<Map<String, Object?>> _answerTo(Map<String, dynamic> message) async {
    final now = pcNow?.call();
    final since = now?.since;
    final want = message['want'];
    return {
      'ok': true,
      if (now != null)
        'now': {
          'status': now.status.name,
          if (now.app != null) 'app': now.app,
          // Sent as an age, because the two clocks may differ.
          if (since != null)
            'openMs': DateTime.now().difference(since).inMilliseconds,
        },
      if (want is Map<String, dynamic>) 'day': await _pcDay(database, want),
      if (message['wantIcons'] case final List names when iconOf != null)
        'icons': {
          for (final name in names.take(_iconsAtOnce).whereType<String>())
            name: switch (await iconOf!(name)) {
              final png? when png.length <= IconStore.maxBytes => base64Encode(
                png,
              ),
              _ => null,
            },
        },
    };
  }

  static const _iconsAtOnce = 6;

  List<String> _nextIcons(Set<String> wanted, Set<String> asked) {
    final icons = this.icons;
    if (icons == null) return const [];
    wanted.removeWhere((app) => asked.contains(app) || icons.has(app));
    final next = wanted.take(_iconsAtOnce).toList();
    wanted.removeAll(next);
    asked.addAll(next);
    return next;
  }

  Future<void> _keepIcons(Object? sent, Set<String> asked) async {
    final icons = this.icons;
    if (icons == null || sent is! Map<String, dynamic>) return;
    var any = false;
    for (final MapEntry(key: app, value: png) in sent.entries) {
      if (png is! String || !asked.contains(app)) continue;
      any = await icons.write(app, base64Decode(png)) || any;
    }
    if (any) onIcons?.call();
  }

  static Stream<String> _lines(
    Stream<List<int>> bytes,
    int Function() limit,
  ) async* {
    var line = BytesBuilder(copy: false);
    await for (final chunk in bytes) {
      var from = 0;
      for (var i = 0; i < chunk.length; i++) {
        if (chunk[i] != 10) continue;
        line.add(chunk.sublist(from, i));
        if (line.length > limit()) throw const FormatException('Too long');
        yield utf8.decode(line.takeBytes());
        from = i + 1;
      }
      line.add(chunk.sublist(from));
      if (line.length > limit()) throw const FormatException('Too long');
    }
  }

  static String _short(Object? value, String otherwise) {
    final text = value is String ? value.trim() : '';
    if (text.isEmpty) return otherwise;
    return text.length > 80 ? text.substring(0, 80) : text;
  }

  Future<void> _receive(String device, Map<String, dynamic> message) async {
    final app = message['app'];
    onPhone(
      PhoneNow(
        device: device,
        screenOn: message['screenOn'] == true,
        app: app is String ? _short(app, 'Unknown') : null,
        // Sent as an age, because the two clocks may differ.
        since: app is String
            ? DateTime.now().subtract(
                Duration(milliseconds: message['openMs'] as int? ?? 0),
              )
            : null,
      ),
    );
    final day = message['day'];
    if (day is Map<String, dynamic>) await savePhoneDay(database, day);
    final health = message['health'];
    if (health is Map<String, dynamic>) {
      await database.saveHealthDay(HealthDay.fromJson(health));
    }
    if (day != null || health != null) onSaved();
  }
}

/// What this PC is doing at this moment. Never window titles.
typedef PcNow = ({TrackingStatus status, String? app, DateTime? since});

/// One day of this PC's own sessions, for `savePcDay` on the phone.
Future<Map<String, Object?>> _pcDay(
  AppUsageDatabase database,
  Map<String, dynamic> want,
) async {
  final (from, to) = _oneDay(want);
  return {
    'from': want['from'],
    'to': want['to'],
    'sessions': [
      for (final s in await database.getSessionsInDateRangeBySource(
        from,
        to,
        source: 'desktop',
      ))
        {
          'app': s.appName,
          'start': s.startTime.millisecondsSinceEpoch,
          'end': (s.endTime ?? s.startTime).millisecondsSinceEpoch,
          'ms': s.durationMs,
        },
    ],
  };
}

(DateTime, DateTime) _oneDay(Map<String, dynamic> day) {
  final from = DateTime.fromMillisecondsSinceEpoch(day['from'] as int);
  final to = DateTime.fromMillisecondsSinceEpoch(day['to'] as int);
  // Only ever one day, so a wrong message can't empty the history.
  if (!to.isAfter(from) || to.difference(from) > const Duration(hours: 26)) {
    throw const FormatException('Not a day');
  }
  return (from, to);
}

/// Replaces what is stored for one phone day with the phone's own record.
Future<void> savePhoneDay(
  AppUsageDatabase database,
  Map<String, dynamic> day,
) => _saveDay(database, day, 'mobile');

/// The same for a day of the PC, on the phone.
Future<void> savePcDay(AppUsageDatabase database, Map<String, dynamic> day) =>
    _saveDay(database, day, 'desktop');

Future<void> _saveDay(
  AppUsageDatabase database,
  Map<String, dynamic> day,
  String source,
) async {
  final (from, to) = _oneDay(day);
  final rows = [
    for (final s in (day['sessions'] as List).cast<Map<String, dynamic>>())
      AppUsageSessionsCompanion.insert(
        appName: s['app'] as String,
        startTime: DateTime.fromMillisecondsSinceEpoch(s['start'] as int),
        endTime: Value(DateTime.fromMillisecondsSinceEpoch(s['end'] as int)),
        durationMs: s['ms'] as int,
        source: Value(source),
      ),
  ];
  final home = [for (final h in (day['home'] as List? ?? const [])) '$h'];
  // Together, so no screen ever sees the day half replaced.
  await database.transaction(() async {
    await (database.delete(database.appUsageSessions)..where(
          (t) =>
              t.source.equals(source) &
              t.startTime.isBiggerOrEqualValue(from) &
              t.startTime.isSmallerThanValue(to),
        ))
        .go();
    // The home screen used to be counted as an app.
    if (home.isNotEmpty) {
      await (database.delete(
        database.appUsageSessions,
      )..where((t) => t.source.equals(source) & t.appName.isIn(home))).go();
    }
    await database.insertMobileSessions(rows);
  });
}
