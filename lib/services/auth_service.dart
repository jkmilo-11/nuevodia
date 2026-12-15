import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../database/database_helper.dart';
import '../models/user.dart';
import 'password_hasher/password_hasher.dart';

/// Error de inicio de sesión bloqueado por demasiados intentos.
class TooManyAttemptsException implements Exception {
  TooManyAttemptsException(this.wait);

  final Duration wait;

  @override
  String toString() =>
      'Demasiados intentos fallidos. Espera ${wait.inSeconds} segundos '
      'antes de volver a intentarlo.';
}

class AuthService {
  AuthService({DateTime Function()? clock}) : _now = clock ?? DateTime.now;

  final DatabaseHelper _helper = DatabaseHelper.instance;
  final DateTime Function() _now;

  /// Iteraciones de PBKDF2 para contraseñas nuevas.
  static const int _pbkdf2Iterations = 60000;
  static const String _pbkdf2Prefix = 'pbkdf2-sha256';

  /// Intentos fallidos permitidos antes de hacer esperar.
  static const int maxFailedAttempts = 5;

  // Intentos fallidos por correo, compartidos por toda la app.
  static final Map<String, ({int failures, DateTime? lockedUntil})> _attempts =
      {};

  @visibleForTesting
  static void resetAttempts() => _attempts.clear();

  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Contraseñas tan comunes que se adivinan en segundos.
  static const Set<String> _commonPasswords = {
    '12345678',
    '123456789',
    '1234567890',
    '87654321',
    '11111111',
    '00000000',
    '12341234',
    '11223344',
    'password',
    'password1',
    'contraseña',
    'contrasena',
    'qwertyui',
    'qwerty123',
    'abcd1234',
    'abc12345',
    'iloveyou',
    'colombia',
    'colombia1',
    'nuevodia',
    'nuevodia1',
    'admin123',
    'bienvenido',
    'teamo123',
    'america1',
  };

  /// Explica qué le falta a una contraseña, o `null` si es aceptable.
  static String? passwordProblem(String password) {
    if (password.length < 8) {
      return 'Usa al menos 8 caracteres.';
    }
    if (!RegExp(r'[A-Za-zÁÉÍÓÚáéíóúÑñ]').hasMatch(password) ||
        !RegExp(r'\d').hasMatch(password)) {
      return 'Combina letras y números.';
    }
    if (_commonPasswords.contains(password.toLowerCase())) {
      return 'Esa contraseña es muy común; elige otra.';
    }
    return null;
  }

  static String? emailProblem(String email) {
    if (email.trim().isEmpty) return 'Escribe tu correo.';
    if (!_emailPattern.hasMatch(email.trim().toLowerCase())) {
      return 'Ingresa un correo válido.';
    }
    return null;
  }

  String _generateSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64Encode(bytes);
  }

  /// Hash con PBKDF2-HMAC-SHA256, guardado como
  /// `pbkdf2-sha256$<iteraciones>$<hash hex>`.
  Future<String> _hashPassword(
    String password,
    String salt, {
    int iterations = _pbkdf2Iterations,
  }) async {
    final bytes = await pbkdf2Sha256(password, salt, iterations);
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '$_pbkdf2Prefix\$$iterations\$$hex';
  }

  /// Formato antiguo (un solo SHA-256). Solo se usa para validar cuentas
  /// creadas antes del cambio y migrarlas al nuevo formato.
  String _legacyHashPassword(String password, String salt) {
    return sha256.convert(utf8.encode('$salt:$password')).toString();
  }

  Future<bool> _verifyPassword(
    String password,
    String salt,
    String storedHash,
  ) async {
    if (storedHash.startsWith('$_pbkdf2Prefix\$')) {
      final parts = storedHash.split('\$');
      final iterations = parts.length == 3 ? int.tryParse(parts[1]) : null;
      if (iterations == null || iterations <= 0) return false;
      return _constantTimeEquals(
        await _hashPassword(password, salt, iterations: iterations),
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
    final cleanEmail = email.trim().toLowerCase();

    if (name.trim().isEmpty) {
      throw Exception('Ingresa tu nombre.');
    }
    final emailError = emailProblem(cleanEmail);
    if (emailError != null) throw Exception(emailError);
    final passwordError = passwordProblem(password);
    if (passwordError != null) throw Exception(passwordError);

    final db = await _helper.database;
    final existing = await db.query(
      'users',
      where: 'email = ?',
      whereArgs: [cleanEmail],
    );
    if (existing.isNotEmpty) {
      throw Exception('Este correo ya está registrado.');
    }

    final salt = _generateSalt();
    return db.insert('users', {
      'name': name.trim(),
      'email': cleanEmail,
      'password_hash': await _hashPassword(password, salt),
      'salt': salt,
      'created_at': _now().toIso8601String(),
    });
  }

  /// Devuelve el usuario si el correo y la contraseña son correctos, o
  /// `null` si no. Tras [maxFailedAttempts] fallos seguidos con el mismo
  /// correo lanza [TooManyAttemptsException], con esperas que se duplican.
  Future<AppUser?> login({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final state = _attempts[cleanEmail];
    final lockedUntil = state?.lockedUntil;
    if (lockedUntil != null && _now().isBefore(lockedUntil)) {
      throw TooManyAttemptsException(lockedUntil.difference(_now()));
    }

    final db = await _helper.database;
    final users = await db.query(
      'users',
      where: 'email = ?',
      whereArgs: [cleanEmail],
      limit: 1,
    );

    final user = users.isEmpty ? null : users.first;
    final valid =
        user != null &&
        await _verifyPassword(
          password,
          user['salt'] as String,
          user['password_hash'] as String,
        );

    if (!valid) {
      _registerFailure(cleanEmail);
      return null;
    }
    _attempts.remove(cleanEmail);

    // Migrar contraseñas guardadas con el formato antiguo.
    final storedHash = user['password_hash'] as String;
    if (!storedHash.startsWith('$_pbkdf2Prefix\$')) {
      await _storePassword(user['id'] as int, password);
    }

    return AppUser.fromMap(user);
  }

  void _registerFailure(String email) {
    final failures = (_attempts[email]?.failures ?? 0) + 1;
    DateTime? lockedUntil;
    if (failures >= maxFailedAttempts) {
      // 30 s, 60 s, 120 s... hasta 15 minutos.
      final seconds = min(30 * pow(2, failures - maxFailedAttempts), 900);
      lockedUntil = _now().add(Duration(seconds: seconds.toInt()));
    }
    _attempts[email] = (failures: failures, lockedUntil: lockedUntil);
  }

  Future<void> _storePassword(int userId, String password) async {
    final db = await _helper.database;
    final salt = _generateSalt();
    await db.update(
      'users',
      {'password_hash': await _hashPassword(password, salt), 'salt': salt},
      where: 'id = ?',
      whereArgs: [userId],
    );
  }

  /// Usuario por id (para restaurar una sesión guardada).
  Future<AppUser?> getUser(int userId) async {
    final db = await _helper.database;
    final users = await db.query(
      'users',
      columns: ['id', 'name', 'email'],
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    return users.isEmpty ? null : AppUser.fromMap(users.first);
  }

  /// Comprueba la contraseña de un usuario ya autenticado (para acciones
  /// sensibles como cambiarla o borrar la cuenta).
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

  Future<void> changePassword({
    required int userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    if (!await checkPassword(userId: userId, password: currentPassword)) {
      throw Exception('La contraseña actual no es correcta.');
    }
    final problem = passwordProblem(newPassword);
    if (problem != null) throw Exception(problem);
    await _storePassword(userId, newPassword);
  }

  /// Borra la cuenta y todos sus datos.
  Future<void> deleteAccount({
    required int userId,
    required String password,
  }) async {
    if (!await checkPassword(userId: userId, password: password)) {
      throw Exception('La contraseña no es correcta.');
    }
    final db = await _helper.database;
    await db.transaction((txn) async {
      for (final table in [
        'savings_contributions',
        'monthly_income',
        'movements',
        'savings_goals',
      ]) {
        await txn.delete(table, where: 'user_id = ?', whereArgs: [userId]);
      }
      await txn.delete('users', where: 'id = ?', whereArgs: [userId]);
    });
  }
}
