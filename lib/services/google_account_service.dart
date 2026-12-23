import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';
import '../models/user.dart';
import '../utils/app_exception.dart';
import '../utils/input_limits.dart';
import 'auth_service.dart';
import 'crypto/data_cipher.dart';
import 'crypto/data_vault.dart';
import 'google_auth.dart';

/// Cuentas de este teléfono que se abren con Google.
///
/// Google confirma quién es la persona, pero no da una clave para abrir sus
/// datos. Por eso la clave de datos se guarda en la base envuelta con un
/// secreto aleatorio que solo está en el almacén protegido del teléfono.
class GoogleAccountService {
  GoogleAccountService({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final DatabaseHelper _helper = DatabaseHelper.instance;
  final AuthService _auth = AuthService();

  static String _secretKey(int userId) => 'nuevodia_google_$userId';

  static DataCipher _wrapCipher(List<int> secret) => DataCipher(
    Uint8List.fromList(
      Hmac(sha256, secret).convert(utf8.encode('nuevodia/google')).bytes,
    ),
  );

  /// Abre la cuenta conectada a [identity], o devuelve `null` si no hay una
  /// en este teléfono.
  Future<AppUser?> open(GoogleIdentity identity) async {
    final db = await _helper.database;
    final rows = await db.query(
      'google_links',
      where: 'google_id = ?',
      whereArgs: [identity.id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final userId = rows.first['user_id'] as int;
    try {
      final secret = await _storage.read(key: _secretKey(userId));
      final key = _wrapCipher(base64Decode(secret!))
          .decrypt(rows.first['wrapped_key'] as Uint8List, 'google_key');
      DataVault.unlock(userId, DataCipher(key));
      return await _auth.getUser(userId);
    } catch (_) {
      // El almacén del teléfono se borró. Con contraseña se puede volver a
      // conectar; sin ella, los datos ya no se pueden abrir.
      if (await _auth.hasPassword(userId)) {
        await db.delete(
          'google_links',
          where: 'user_id = ?',
          whereArgs: [userId],
        );
        return null;
      }
      throw const AppException(
        'Este teléfono perdió la clave de tus datos. Crea otra cuenta con '
        'otro correo e importa tu último respaldo.',
      );
    }
  }

  /// Hay una cuenta con ese correo: para conectarla se pide su contraseña.
  Future<bool> emailHasAccount(String email) async {
    final db = await _helper.database;
    final rows = await db.query(
      'users',
      columns: ['id'],
      where: 'email = ?',
      whereArgs: [email],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Crea una cuenta sin contraseña, que se abre con Google.
  Future<AppUser> create(GoogleIdentity identity) async {
    final name = identity.name.length > InputLimits.name
        ? identity.name.substring(0, InputLimits.name)
        : identity.name;
    final userId = await _auth.registerWithoutPassword(
      name: name,
      email: identity.email,
    );
    try {
      await link(userId, identity);
    } catch (_) {
      // Sin la conexión, nadie podría abrir la cuenta recién creada.
      await _auth.deleteAccount(userId: userId);
      rethrow;
    }
    return (await _auth.getUser(userId))!;
  }

  /// Conecta Google a una cuenta cuya clave de datos ya está abierta.
  Future<void> link(int userId, GoogleIdentity identity) async {
    final db = await _helper.database;
    final other = await db.query(
      'google_links',
      where: 'google_id = ? AND user_id != ?',
      whereArgs: [identity.id, userId],
      limit: 1,
    );
    if (other.isNotEmpty) {
      throw const AppException(
        'Esa cuenta de Google ya está conectada a otra cuenta de NuevoDia.',
      );
    }
    final secret = DataCipher.randomBytes(32);
    await _storage.write(key: _secretKey(userId), value: base64Encode(secret));
    await db.insert('google_links', {
      'user_id': userId,
      'google_id': identity.id,
      'wrapped_key': _wrapCipher(secret)
          .encrypt(DataVault.cipherFor(userId).keyBytes, 'google_key'),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<bool> isLinked(int userId) async {
    final db = await _helper.database;
    final rows = await db.query(
      'google_links',
      columns: ['user_id'],
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    return rows.isNotEmpty;
  }

  /// Olvida el secreto de una cuenta borrada.
  Future<void> forget(int userId) async {
    try {
      await _storage.delete(key: _secretKey(userId));
    } catch (_) {}
  }
}
