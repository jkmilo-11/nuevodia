import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../utils/app_exception.dart';
import 'data_cipher.dart';

/// Claves de datos de las cuentas con sesión abierta, solo en memoria.
///
/// La clave de cada cuenta se obtiene al iniciar sesión (a partir de la
/// contraseña) o al recuperar una sesión guardada (a partir de su token).
/// Sin ella los datos guardados en el dispositivo son ilegibles.
abstract final class DataVault {
  static final Map<int, DataCipher> _ciphers = {};

  static void unlock(int userId, DataCipher cipher) =>
      _ciphers[userId] = cipher;

  static void lock(int userId) => _ciphers.remove(userId);

  static bool isUnlocked(int userId) => _ciphers.containsKey(userId);

  /// Clave de la cuenta; si la sesión ya no está abierta, pide volver a
  /// entrar.
  static DataCipher cipherFor(int userId) {
    final cipher = _ciphers[userId];
    if (cipher == null) {
      throw const AppException(
        'Tu sesión se cerró. Vuelve a iniciar sesión para ver tus datos.',
      );
    }
    return cipher;
  }

  @visibleForTesting
  static void lockAll() => _ciphers.clear();
}
