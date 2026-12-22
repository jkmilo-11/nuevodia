import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../database/database_helper.dart';
import '../models/user.dart';
import 'auth_service.dart';
import 'crypto/data_cipher.dart';
import 'crypto/data_vault.dart';

/// Recuerda la sesión en este dispositivo durante [duration] si el usuario
/// lo pide, para no pedir la contraseña cada vez que se abre la app.
///
/// En el dispositivo solo se guarda un token aleatorio de 32 bytes. En la
/// base se guarda su hash y la clave de datos de la cuenta envuelta con una
/// clave derivada del token. Sin el token no se puede abrir la sesión ni
/// leer los datos, y no sirve cambiar un id de usuario para entrar a otra
/// cuenta. También guarda el correo (nunca la contraseña) si se pide.
class SessionService {
  SessionService({FlutterSecureStorage? storage, DateTime Function()? clock})
    : _storage = storage ?? const FlutterSecureStorage(),
      _now = clock ?? DateTime.now;

  static const Duration duration = Duration(days: 30);
  static const String _key = 'nuevodia_session';
  static const String _emailKey = 'remembered_login_email';

  // Versiones anteriores guardaban la contraseña en texto plano con esta
  // clave. Ya no se guarda; solo se borra si existe.
  static const String _legacyPasswordKey = 'remembered_login_password';

  final FlutterSecureStorage _storage;
  final DateTime Function() _now;
  final DatabaseHelper _helper = DatabaseHelper.instance;

  static Future<void> _lastOperation = Future.value();

  /// Guardar, recuperar y olvidar la sesión van de a uno: si se cruzaran,
  /// cerrar sesión podría dejar guardada la que se estaba creando.
  static Future<T> _inOrder<T>(Future<T> Function() operation) {
    final result = _lastOperation.then((_) => operation());
    _lastOperation = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  static String _hash(List<int> token) => sha256.convert(token).toString();

  static DataCipher _wrapCipher(List<int> token) => DataCipher(
    Uint8List.fromList(
      Hmac(sha256, token).convert(utf8.encode('nuevodia/session')).bytes,
    ),
  );

  /// Recuerda la sesión del usuario, cuya clave de datos debe estar abierta.
  Future<void> save(int userId) => _inOrder(() => _save(userId));

  Future<void> _save(int userId) async {
    await _clear();
    final token = DataCipher.randomBytes(32);
    final now = _now();
    final db = await _helper.database;
    await db.insert('sessions', {
      'user_id': userId,
      'token_hash': _hash(token),
      'wrapped_key': _wrapCipher(token)
          .encrypt(DataVault.cipherFor(userId).keyBytes, 'session_key'),
      'created_at': now.toIso8601String(),
      'expires_at': now.add(duration).toIso8601String(),
    });
    await _storage.write(key: _key, value: base64Encode(token));
  }

  Future<List<int>?> _storedToken() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      final token = base64Decode(raw);
      return token.length == 32 ? token : null;
    } catch (_) {
      return null;
    }
  }

  /// Usuario de la sesión recordada (con su clave de datos ya abierta), o
  /// `null` si no hay una vigente.
  Future<AppUser?> restore() => _inOrder(_restore);

  Future<AppUser?> _restore() async {
    try {
      final token = await _storedToken();
      if (token == null) {
        // Puede haber una sesión de una versión anterior ({userId, ...}):
        // ya no es válida.
        await _storage.delete(key: _key);
        return null;
      }
      final db = await _helper.database;
      await db.delete(
        'sessions',
        where: 'expires_at < ?',
        whereArgs: [_now().toIso8601String()],
      );
      final rows = await db.query(
        'sessions',
        where: 'token_hash = ?',
        whereArgs: [_hash(token)],
        limit: 1,
      );
      if (rows.isEmpty) {
        await _clear();
        return null;
      }
      final userId = rows.first['user_id'] as int;
      final key = _wrapCipher(token)
          .decrypt(rows.first['wrapped_key'] as Uint8List, 'session_key');
      DataVault.unlock(userId, DataCipher(key));
      final user = await AuthService().getUser(userId);
      if (user == null) await _clear();
      return user;
    } catch (_) {
      // Una sesión ilegible se descarta: solo hay que volver a entrar.
      await _clear();
      return null;
    }
  }

  /// Hay una sesión recordada en este dispositivo.
  Future<bool> hasSavedSession() async => await _storedToken() != null;

  /// Olvida la sesión de este dispositivo (en el almacenamiento y en la
  /// base).
  Future<void> clear() => _inOrder(_clear);

  Future<void> _clear() async {
    try {
      final token = await _storedToken();
      if (token != null) {
        final db = await _helper.database;
        await db.delete(
          'sessions',
          where: 'token_hash = ?',
          whereArgs: [_hash(token)],
        );
      }
    } catch (_) {}
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
  }

  /// Correo recordado en este dispositivo, si hay uno. De paso borra la
  /// contraseña que guardaban versiones antiguas.
  Future<String?> rememberedEmail() async {
    try {
      await _storage.delete(key: _legacyPasswordKey);
    } catch (_) {}
    return _storage.read(key: _emailKey);
  }

  /// Guarda el correo, o lo olvida si [email] es `null`.
  Future<void> rememberEmail(String? email) async {
    if (email == null) {
      await _storage.delete(key: _emailKey);
    } else {
      await _storage.write(key: _emailKey, value: email);
    }
  }

  /// Olvida el correo si es el de [email] (al borrar esa cuenta).
  Future<void> forgetEmail(String email) async {
    try {
      if (await _storage.read(key: _emailKey) == email) {
        await _storage.delete(key: _emailKey);
      }
    } catch (_) {}
  }
}
