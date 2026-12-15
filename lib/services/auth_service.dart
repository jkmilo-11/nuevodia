import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../database/database_helper.dart';

class AuthService {
  final DatabaseHelper _helper = DatabaseHelper.instance;

  String _generateSalt() {
    final random = Random.secure();

    final bytes = List<int>.generate(16, (_) => random.nextInt(256));

    return base64Encode(bytes);
  }

  /// Iteraciones de PBKDF2. Es un equilibrio entre seguridad y el tiempo
  /// que tarda el inicio de sesión en web (unos 0,5–1 s con este valor).
  static const int _pbkdf2Iterations = 60000;
  static const String _pbkdf2Prefix = 'pbkdf2-sha256';

  /// Hash con PBKDF2-HMAC-SHA256. Se guarda como
  /// `pbkdf2-sha256$<iteraciones>$<hash hex>`.
  String _hashPassword(
    String password,
    String salt, {
    int iterations = _pbkdf2Iterations,
  }) {
    final hmac = Hmac(sha256, utf8.encode(password));
    // PBKDF2 con un único bloque de 32 bytes (longitud del SHA-256).
    var u = hmac.convert([...utf8.encode(salt), 0, 0, 0, 1]).bytes;
    final result = List<int>.from(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < result.length; j++) {
        result[j] ^= u[j];
      }
    }
    final hex = result.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '$_pbkdf2Prefix\$$iterations\$$hex';
  }

  /// Formato antiguo (un solo SHA-256). Solo se usa para validar cuentas
  /// creadas antes del cambio y migrarlas al nuevo formato.
  String _legacyHashPassword(String password, String salt) {
    final bytes = utf8.encode('$salt:$password');
    return sha256.convert(bytes).toString();
  }

  bool _verifyPassword(String password, String salt, String storedHash) {
    if (storedHash.startsWith('$_pbkdf2Prefix\$')) {
      final parts = storedHash.split('\$');
      final iterations = parts.length == 3 ? int.tryParse(parts[1]) : null;
      if (iterations == null || iterations <= 0) return false;
      return _constantTimeEquals(
        _hashPassword(password, salt, iterations: iterations),
        storedHash,
      );
    }
    return _constantTimeEquals(_legacyHashPassword(password, salt), storedHash);
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  Future<int> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final db = await _helper.database;

    final cleanEmail = email.trim().toLowerCase();

    if (name.trim().isEmpty) {
      throw Exception('Ingresa tu nombre.');
    }

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(cleanEmail)) {
      throw Exception('Ingresa un correo válido.');
    }

    if (password.length < 8) {
      throw Exception('La contraseña debe tener al menos 8 caracteres.');
    }

    final existing = await db.query(
      'users',
      where: 'email = ?',
      whereArgs: [cleanEmail],
    );

    if (existing.isNotEmpty) {
      throw Exception('Este correo ya está registrado.');
    }

    final salt = _generateSalt();

    return await db.insert('users', {
      'name': name.trim(),
      'email': cleanEmail,
      'password_hash': _hashPassword(password, salt),
      'salt': salt,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<Map<String, dynamic>?> login({
    required String email,
    required String password,
  }) async {
    final db = await _helper.database;

    final users = await db.query(
      'users',
      where: 'email = ?',
      whereArgs: [email.trim().toLowerCase()],
      limit: 1,
    );

    if (users.isEmpty) return null;

    final user = users.first;

    final salt = user['salt'] as String;
    final storedHash = user['password_hash'] as String;

    if (!_verifyPassword(password, salt, storedHash)) return null;

    // Migrar contraseñas guardadas con el formato antiguo.
    if (!storedHash.startsWith('$_pbkdf2Prefix\$')) {
      final newSalt = _generateSalt();
      await db.update(
        'users',
        {'password_hash': _hashPassword(password, newSalt), 'salt': newSalt},
        where: 'id = ?',
        whereArgs: [user['id']],
      );
    }

    // No se devuelve el hash ni la sal al resto de la app.
    return {'id': user['id'], 'name': user['name'], 'email': user['email']};
  }

  /// Comprueba la contraseña de un usuario ya autenticado (para acciones
  /// sensibles como borrar la cuenta).
  Future<bool> checkPassword({
    required int userId,
    required String password,
  }) async {
    final db = await _helper.database;
    final users = await db.query(
      'users',
      columns: ['salt', 'password_hash'],
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (users.isEmpty) return false;
    return _verifyPassword(
      password,
      users.first['salt'] as String,
      users.first['password_hash'] as String,
    );
  }

  /// Borra la cuenta y todos sus datos (ingresos, gastos y metas).
  Future<void> deleteAccount({
    required int userId,
    required String password,
  }) async {
    if (!await checkPassword(userId: userId, password: password)) {
      throw Exception('La contraseña no es correcta.');
    }
    final db = await _helper.database;
    await db.transaction((txn) async {
      for (final table in ['monthly_income', 'movements', 'savings_goals']) {
        await txn.delete(table, where: 'user_id = ?', whereArgs: [userId]);
      }
      await txn.delete('users', where: 'id = ?', whereArgs: [userId]);
    });
  }
}
