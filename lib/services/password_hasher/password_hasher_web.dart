import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'pbkdf2.dart';

Future<List<int>> pbkdf2Sha256(
  String password,
  String salt,
  int iterations,
) async {
  try {
    final subtle = web.window.crypto.subtle;
    final key = await subtle
        .importKey(
          'raw',
          Uint8List.fromList(utf8.encode(password)).toJS,
          'PBKDF2'.toJS,
          false,
          ['deriveBits'.toJS].toJS,
        )
        .toDart;
    final params =
        {'name': 'PBKDF2', 'hash': 'SHA-256', 'iterations': iterations}.jsify()
            as JSObject;
    params.setProperty('salt'.toJS, Uint8List.fromList(utf8.encode(salt)).toJS);
    final bits = await subtle.deriveBits(params, key, 256).toDart;
    return bits.toDart.asUint8List().toList();
  } catch (_) {
    // Sin la API (por ejemplo, una página servida sin HTTPS), se usa la
    // versión en Dart: más lenta, pero con el mismo resultado.
    return pbkdf2Sha256Dart(password, salt, iterations);
  }
}
