import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:focustrack/database/app_usage_database.dart';
import 'package:focustrack/services/icon_store.dart';
import 'package:focustrack/services/link_cipher.dart';
import 'package:focustrack/services/link_code.dart';
import 'package:focustrack/services/phone_link.dart';
import 'package:focustrack/services/tracking_engine.dart';

import 'support.dart';

/// What LiveSync.kt does, in Dart.
class _Phone {
  final Socket socket;
  final StreamIterator<String> lines;
  LinkCipher? cipher;
  _Phone(this.socket)
    : lines = StreamIterator(
        socket
            .cast<List<int>>()
            .transform(utf8.decoder)
            .transform(const LineSplitter()),
      );

  static Future<_Phone> connect(int port) async =>
      _Phone(await Socket.connect('127.0.0.1', port));

  Future<String?> next() async => await lines.moveNext() ? lines.current : null;

  Future<Map<String, dynamic>> greet(LinkCode code) async {
    final hello = jsonDecode((await next())!) as Map<String, dynamic>;
    final pc = hello['nonce'] as String;
    final mine = LinkCode.nonce();
    socket.write(
      '${jsonEncode({'proof': code.sign('phone', pc), 'nonce': mine, 'device': 'Test phone'})}\n',
    );
    final welcome = jsonDecode((await next())!) as Map<String, dynamic>;
    if (welcome['ok'] == true) {
      expect(code.verify('pc', mine, welcome['proof']), isTrue);
      cipher = LinkCipher(
        receive: code.sessionKey('pc', pc, mine),
        send: code.sessionKey('phone', pc, mine),
      );
    }
    return welcome;
  }

  Future<Map<String, dynamic>> ask(Map<String, Object?> message) async {
    socket.write('${await cipher!.seal(jsonEncode(message))}\n');
    return jsonDecode(await cipher!.open((await next())!))
        as Map<String, dynamic>;
  }

  Future<void> send(Map<String, Object?> message) async =>
      expect(await ask(message), {'ok': true});
}

void main() {
  late AppUsageDatabase db;
  late LinkCode code;
  late PhoneLink link;
  final states = <PhoneNow?>[];
  var saved = 0;

  final midnight = DateTime(2026, 12, 22);
  Map<String, Object?> day(int minutes) => {
    'from': midnight.millisecondsSinceEpoch,
    'to': DateTime(2026, 12, 23).millisecondsSinceEpoch,
    'sessions': [
      {
        'app': 'YouTube',
        'start': midnight.millisecondsSinceEpoch + 3600000,
        'end': midnight.millisecondsSinceEpoch + 3600000 + minutes * 60000,
        'ms': minutes * 60000,
      },
    ],
  };

  setUpAll(() async => code = await LinkCode.of('ABCD2345'));
  setUp(() async {
    db = memoryDatabase();
    states.clear();
    saved = 0;
    link = PhoneLink(
      database: db,
      code: code,
      port: 0,
      onPhone: states.add,
      onSaved: () => saved++,
    );
    await link.start();
  });
  tearDown(() async {
    await link.stop();
    await db.close();
  });

  Future<List<int>> stored() async => [
    for (final s in await db.getAllSessions()) s.durationMs ~/ 60000,
  ];

  test('a phone shows live, and each day replaces the one before', () async {
    final phone = await _Phone.connect(link.boundPort);
    expect((await phone.greet(code))['ok'], isTrue);
    await phone.send({
      'screenOn': true,
      'app': 'YouTube',
      'openMs': 60000,
      'day': day(10),
    });
    expect(states.last!.app, 'YouTube');
    expect(
      DateTime.now().difference(states.last!.since!).inSeconds,
      closeTo(60, 2),
    );
    expect(await stored(), [10]);
    await phone.send({'screenOn': true, 'day': day(12)});
    expect(await stored(), [12]);
    expect(saved, 2);
    phone.socket.destroy();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(states.last, isNull);
  });

  test('a phone that comes back replaces its lost connection', () async {
    final first = await _Phone.connect(link.boundPort);
    await first.greet(code);
    final second = await _Phone.connect(link.boundPort);
    await second.greet(code);
    await second.send({'screenOn': false, 'day': day(5)});
    expect(await first.next(), isNull);
    expect(states.last, isNotNull);
    expect(await stored(), [5]);
    second.socket.destroy();
  });

  test('a wrong code gets nothing in', () async {
    final stranger = await _Phone.connect(link.boundPort);
    final answer = await stranger.greet(await LinkCode.of('ZZZZ9999'));
    expect(answer, {'error': 'code'});
    stranger.socket.write('${jsonEncode({'day': day(99)})}\n');
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    expect(await stored(), isEmpty);
    expect(states, isEmpty);
    stranger.socket.destroy();
  });

  test('a line that was changed or repeated ends the connection', () async {
    final phone = await _Phone.connect(link.boundPort);
    await phone.greet(code);
    final line = await phone.cipher!.seal(
      jsonEncode({'screenOn': true, 'day': day(7)}),
    );
    phone.socket.write('$line\n');
    await phone.cipher!.open((await phone.next())!);
    phone.socket.write('$line\n');
    expect(await phone.next(), isNull);
    expect(saved, 1);
  });

  group('with something to give back', () {
    late Directory folder;
    late PhoneLink pc;
    var arrived = 0;
    final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);

    setUp(() async {
      arrived = 0;
      folder = await Directory.systemTemp.createTemp('focustrack-icons');
      pc = PhoneLink(
        database: db,
        code: code,
        port: 0,
        onPhone: states.add,
        onSaved: () => saved++,
        onIcons: () => arrived++,
        icons: IconStore(folder),
        iconOf: (app) async => app == 'Code' ? png : null,
        pcNow: () => (
          status: TrackingStatus.active,
          app: 'Code',
          since: DateTime.now().subtract(const Duration(minutes: 2)),
        ),
      );
      await pc.start();
      final start = midnight.add(const Duration(hours: 9));
      await db.insertSession(
        AppUsageSessionsCompanion.insert(
          appName: 'Code',
          windowTitle: const Value('secret.txt'),
          startTime: start,
          endTime: Value(start.add(const Duration(minutes: 30))),
          durationMs: 30 * 60000,
        ),
      );
    });
    tearDown(() async {
      await pc.stop();
      await folder.delete(recursive: true);
    });

    test('the phone gets the PC live, and its day without titles', () async {
      final phone = await _Phone.connect(pc.boundPort);
      await phone.greet(code);
      final answer = await phone.ask({
        'screenOn': true,
        'day': day(10),
        'want': {
          'from': midnight.millisecondsSinceEpoch,
          'to': DateTime(2026, 12, 23).millisecondsSinceEpoch,
        },
      });
      expect(answer['now']['app'], 'Code');
      expect(answer['now']['status'], 'active');
      expect(answer['now']['openMs'], closeTo(120000, 2000));
      expect('$answer', isNot(contains('secret')));

      // On the phone: only the PC's day changes, however often it comes.
      final onPhone = memoryDatabase();
      await savePhoneDay(onPhone, day(10));
      final sent = answer['day'] as Map<String, dynamic>;
      await savePcDay(onPhone, sent);
      await savePcDay(onPhone, sent);
      expect([
        for (final s in await onPhone.getAllSessions()) (s.source, s.appName),
      ], unorderedEquals([('mobile', 'YouTube'), ('desktop', 'Code')]));
      await onPhone.close();
      phone.socket.destroy();
    });

    test('icons go both ways, once each', () async {
      final phone = await _Phone.connect(pc.boundPort);
      await phone.greet(code);
      final first = await phone.ask({
        'day': day(10),
        'wantIcons': ['Code', 'Unknown'],
      });
      expect(first['icons'], {'Code': base64Encode(png), 'Unknown': null});
      expect(first['wantIcons'], ['YouTube']);
      final second = await phone.ask({
        'day': day(11),
        'icons': {
          'YouTube': base64Encode(png),
          'Not asked for': base64Encode(png),
        },
      });
      expect(second.containsKey('wantIcons'), isFalse);
      expect(arrived, 1);
      expect(await IconStore(folder).read('YouTube'), png);
      expect(IconStore(folder).has('Not asked for'), isFalse);
      phone.socket.destroy();
    });

    test('what is no icon is not kept', () async {
      final store = IconStore(folder);
      expect(await store.write('a', Uint8List.fromList([1, 2, 3, 4])), isFalse);
      expect(
        await store.write('b', Uint8List(IconStore.maxBytes + 1)),
        isFalse,
      );
      expect(folder.listSync(), isEmpty);
    });

    test('more than a day of the PC is refused', () async {
      final phone = await _Phone.connect(pc.boundPort);
      await phone.greet(code);
      final line = await phone.cipher!.seal(
        jsonEncode({
          'want': {'from': 0, 'to': midnight.millisecondsSinceEpoch},
        }),
      );
      phone.socket.write('$line\n');
      expect(await phone.next(), isNull);
    });
  });

  test('a message about more than a day is refused', () async {
    await expectLater(
      savePhoneDay(db, {...day(1), 'from': 0}),
      throwsFormatException,
    );
  });
}
