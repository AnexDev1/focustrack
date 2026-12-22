import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:focustrack/services/background.dart';
import 'package:focustrack/services/friend_lock.dart';

/// The code that pairs a phone with this PC. Neither side ever sends it: each
/// proves it knows the code by signing a number the other one made up.
class LinkCode {
  /// As shown to the user, without the dash.
  final String code;

  /// Slowly derived from the code, so a listener can't try codes quickly.
  final List<int> key;

  const LinkCode(this.code, this.key);

  // No letters or digits that look alike.
  static const _letters = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  static const length = 8;
  static const rounds = 60000;
  static final salt = utf8.encode('focustrack-link1');

  static String random() {
    final r = Random.secure();
    return [
      for (var i = 0; i < length; i++) _letters[r.nextInt(_letters.length)],
    ].join();
  }

  static Future<LinkCode> of(String code) async => LinkCode(
    code,
    base64Decode(
      await inBackground(pbkdf2Sha256, (code, base64Encode(salt), rounds)),
    ),
  );

  String get pretty => '${code.substring(0, 4)}-${code.substring(4)}';

  /// [role] keeps an answer from one side being reused by the other.
  String sign(String role, String nonce) =>
      Hmac(sha256, key).convert(utf8.encode('$role:$nonce')).toString();

  /// A key for one direction of one connection.
  List<int> sessionKey(String from, String pcNonce, String phoneNonce) => Hmac(
    sha256,
    key,
  ).convert(utf8.encode('key:$from:$pcNonce:$phoneNonce')).bytes;

  bool verify(String role, String nonce, Object? signature) {
    final expected = sign(role, nonce);
    if (signature is! String || signature.length != expected.length) {
      return false;
    }
    var difference = 0;
    for (var i = 0; i < expected.length; i++) {
      difference |= expected.codeUnitAt(i) ^ signature.codeUnitAt(i);
    }
    return difference == 0;
  }

  static String nonce() {
    final r = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }
}
