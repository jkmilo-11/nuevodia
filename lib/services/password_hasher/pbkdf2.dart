import 'dart:convert';

import 'package:crypto/crypto.dart';

/// PBKDF2-HMAC-SHA256 con un bloque de 32 bytes, en Dart puro.
///
/// La sal se usa como texto UTF-8 (así se guardó desde el principio).
List<int> pbkdf2Sha256Dart(String password, String salt, int iterations) {
  final hmac = Hmac(sha256, utf8.encode(password));
  var u = hmac.convert([...utf8.encode(salt), 0, 0, 0, 1]).bytes;
  final result = List<int>.from(u);
  for (var i = 1; i < iterations; i++) {
    u = hmac.convert(u).bytes;
    for (var j = 0; j < result.length; j++) {
      result[j] ^= u[j];
    }
  }
  return result;
}
