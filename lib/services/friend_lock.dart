import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:focustrack/services/background.dart';

/// The password a friend chose. Only a salted, slow hash is kept, so it can
/// be checked but not read back.
class FriendLock {
  /// Who set it, so the user knows whom to ask. May be empty.
  final String friend;
  final String salt;
  final String hash;
  final int rounds;

  const FriendLock({
    required this.friend,
    required this.salt,
    required this.hash,
    required this.rounds,
  });

  static const _rounds = 60000;
  static const minLength = 6;

  static Future<FriendLock> create(
    String password, {
    String friend = '',
  }) async {
    final random = Random.secure();
    final salt = base64Encode([
      for (var i = 0; i < 16; i++) random.nextInt(256),
    ]);
    return FriendLock(
      friend: friend.trim(),
      salt: salt,
      hash: await inBackground(pbkdf2Sha256, (password, salt, _rounds)),
      rounds: _rounds,
    );
  }

  Future<bool> matches(String password) async {
    final other = await inBackground(pbkdf2Sha256, (password, salt, rounds));
    // Compared in constant time out of habit; the hash never leaves here.
    var difference = other.length ^ hash.length;
    for (var i = 0; i < min(other.length, hash.length); i++) {
      difference |= other.codeUnitAt(i) ^ hash.codeUnitAt(i);
    }
    return difference == 0;
  }

  Map<String, dynamic> toJson() => {
    'friend': friend,
    'salt': salt,
    'hash': hash,
    'rounds': rounds,
  };

  factory FriendLock.fromJson(Map<String, dynamic> j) => FriendLock(
    friend: j['friend'] as String,
    salt: j['salt'] as String,
    hash: j['hash'] as String,
    rounds: j['rounds'] as int,
  );
}

/// PBKDF2-HMAC-SHA256, one block, for running in an isolate.
String pbkdf2Sha256((String, String, int) input) {
  final (password, salt, rounds) = input;
  final hmac = Hmac(sha256, utf8.encode(password));
  var block = hmac.convert([...base64Decode(salt), 0, 0, 0, 1]).bytes;
  final result = Uint8List.fromList(block);
  for (var i = 1; i < rounds; i++) {
    block = hmac.convert(block).bytes;
    for (var b = 0; b < result.length; b++) {
      result[b] ^= block[b];
    }
  }
  return base64Encode(result);
}
