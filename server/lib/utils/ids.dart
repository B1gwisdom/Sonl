import 'dart:math';

final Random _secureRandom = Random.secure();

/// 生成 [byteLength] 字节的随机小写十六进制串（长度 = byteLength * 2）。
String randomHex(int byteLength) {
  final buffer = StringBuffer();
  for (var i = 0; i < byteLength; i++) {
    buffer.write(_secureRandom.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

/// 按协议生成带前缀的 16 位十六进制 ID，如 `usr_5f1c2a9b7d3e4f60`。
String generateId(String prefix) => '$prefix${randomHex(8)}';
