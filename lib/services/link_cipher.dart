import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// AES-GCM for one connection. The nonce is a counter, so a line that is
/// repeated, dropped or reordered on the way fails to open.
class LinkCipher {
  final SecretKey _receive, _send;
  int _received = 0, _sent = 0;

  LinkCipher({required List<int> receive, required List<int> send})
    : _receive = SecretKey(receive),
      _send = SecretKey(send);

  static final _aes = AesGcm.with256bits();
  static const _macLength = 16;

  static Uint8List _nonce(int count) =>
      Uint8List(12)..buffer.asByteData().setUint64(4, count);

  Future<String> seal(String text) async {
    final box = await _aes.encrypt(
      utf8.encode(text),
      secretKey: _send,
      nonce: _nonce(_sent++),
    );
    return base64Encode(box.cipherText + box.mac.bytes);
  }

  Future<String> open(String line) async {
    final bytes = base64Decode(line.trim());
    if (bytes.length < _macLength) throw const FormatException('Too short');
    final end = bytes.length - _macLength;
    return utf8.decode(
      await _aes.decrypt(
        SecretBox(
          bytes.sublist(0, end),
          nonce: _nonce(_received++),
          mac: Mac(bytes.sublist(end)),
        ),
        secretKey: _receive,
      ),
    );
  }
}
