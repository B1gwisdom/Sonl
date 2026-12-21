import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../utils/ids.dart';

/// 口令加盐哈希：PBKDF2-HMAC-SHA256。
/// 只存十六进制字符串（salt 与 hash），不存明文口令。
class PasswordHasher {
  const PasswordHasher._();

  static const int iterations = 10000;
  static const int saltByteLength = 16;
  static const int keyByteLength = 32;

  static String generateSalt() => randomHex(saltByteLength);

  static String hash(String password, String saltHex) {
    final salt = _hexDecode(saltHex);
    final derived = _pbkdf2(
      utf8.encode(password),
      salt,
      iterations,
      keyByteLength,
    );
    return _hexEncode(derived);
  }

  static bool verify(String password, String saltHex, String expectedHashHex) {
    final actual = hash(password, saltHex);
    return _constantTimeEquals(actual, expectedHashHex);
  }

  static List<int> _pbkdf2(
    List<int> password,
    List<int> salt,
    int rounds,
    int keyLength,
  ) {
    final hmac = Hmac(sha256, password);
    final output = <int>[];
    var blockIndex = 1;
    while (output.length < keyLength) {
      final blockSalt = <int>[
        ...salt,
        (blockIndex >> 24) & 0xff,
        (blockIndex >> 16) & 0xff,
        (blockIndex >> 8) & 0xff,
        blockIndex & 0xff,
      ];
      var u = hmac.convert(blockSalt).bytes;
      final t = List<int>.from(u);
      for (var i = 1; i < rounds; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      output.addAll(t);
      blockIndex++;
    }
    return output.sublist(0, keyLength);
  }

  static String _hexEncode(List<int> bytes) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  static List<int> _hexDecode(String hex) {
    if (hex.length.isOdd) {
      throw const FormatException('无效的十六进制串');
    }
    final result = <int>[];
    for (var i = 0; i < hex.length; i += 2) {
      result.add(int.parse(hex.substring(i, i + 2), radix: 16));
    }
    return result;
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
