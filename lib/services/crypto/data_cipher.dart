import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Cifrado autenticado AES-256-GCM para los datos de una cuenta.
///
/// Cada valor se guarda como `versión (1 byte) | nonce (12) | cifrado+tag`.
/// El nonce es aleatorio en cada cifrado. El dato asociado ([context]) ata
/// cada valor a la tabla donde se guardó, para que no se pueda copiar un
/// valor cifrado de una tabla a otra sin que falle el descifrado.
class DataCipher {
  DataCipher(Uint8List key) : _key = Uint8List.fromList(key) {
    if (key.length != keyLength) {
      throw ArgumentError('La clave debe tener $keyLength bytes.');
    }
  }

  /// Genera una clave nueva al azar.
  factory DataCipher.random() => DataCipher(randomBytes(keyLength));

  static const int keyLength = 32;
  static const int _nonceLength = 12;
  static const int _tagBits = 128;
  static const int _version = 1;

  final Uint8List _key;

  /// Copia de la clave (para envolverla con otra clave).
  Uint8List get keyBytes => Uint8List.fromList(_key);

  static final Random _random = Random.secure();

  static Uint8List randomBytes(int length) => Uint8List.fromList(
    List<int>.generate(length, (_) => _random.nextInt(256)),
  );

  Uint8List encrypt(List<int> plain, String context) {
    final nonce = randomBytes(_nonceLength);
    final out = _gcm(true, nonce, context).process(Uint8List.fromList(plain));
    return Uint8List.fromList([_version, ...nonce, ...out]);
  }

  /// Descifra; lanza [DecryptionException] si el valor fue alterado, se
  /// cifró con otra clave o en otro [context].
  Uint8List decrypt(Uint8List data, String context) {
    if (data.length < 1 + _nonceLength + _tagBits ~/ 8 || data[0] != _version) {
      throw const DecryptionException();
    }
    final nonce = Uint8List.sublistView(data, 1, 1 + _nonceLength);
    try {
      return _gcm(
        false,
        nonce,
        context,
      ).process(Uint8List.sublistView(data, 1 + _nonceLength));
    } on InvalidCipherTextException {
      throw const DecryptionException();
    }
  }

  Uint8List encryptJson(Map<String, Object?> value, String context) =>
      encrypt(utf8.encode(jsonEncode(value)), context);

  Map<String, Object?> decryptJson(Object? data, String context) {
    if (data is! Uint8List) throw const DecryptionException();
    return jsonDecode(utf8.decode(decrypt(data, context)))
        as Map<String, Object?>;
  }

  GCMBlockCipher _gcm(bool forEncryption, Uint8List nonce, String context) {
    return GCMBlockCipher(AESEngine())..init(
      forEncryption,
      AEADParameters(
        KeyParameter(_key),
        _tagBits,
        nonce,
        Uint8List.fromList(utf8.encode('nuevodia/$context')),
      ),
    );
  }
}

/// Un dato cifrado no se pudo descifrar (clave equivocada o dato alterado).
class DecryptionException implements Exception {
  const DecryptionException();

  @override
  String toString() => 'No se pudieron leer los datos cifrados.';
}
