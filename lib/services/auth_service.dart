import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';
import '../models/user.dart';
import '../utils/app_exception.dart';
import '../utils/input_limits.dart';
import 'crypto/data_cipher.dart';
import 'crypto/data_vault.dart';
import 'password_hasher/password_hasher.dart';

/// Error de inicio de sesión bloqueado por demasiados intentos.
class TooManyAttemptsException extends AppException {
  TooManyAttemptsException(this.wait)
    : super(
        'Demasiados intentos fallidos. Espera ${wait.inSeconds} segundos '
        'antes de volver a intentarlo.',
      );

  final Duration wait;
}

/// Registro, inicio de sesión y credenciales.
///
/// Con la contraseña se calcula una clave maestra (PBKDF2-HMAC-SHA256) y de
/// ella salen dos valores independientes: el verificador que se guarda para
/// comprobar la contraseña y la clave que envuelve la clave de datos de la
/// cuenta. Conocer el verificador no permite obtener la clave de datos.
class AuthService {
  AuthService({DateTime Function()? clock}) : _now = clock ?? DateTime.now;

  final DatabaseHelper _helper = DatabaseHelper.instance;
  final DateTime Function() _now;

  /// Iteraciones de PBKDF2 (recomendación de OWASP para HMAC-SHA256). Las
  /// pruebas la bajan para no tardar.
  @visibleForTesting
  static int pbkdf2Iterations = 600000;

  /// Formato actual: `nd2$<iteraciones>$<verificador hex>`.
  static const String _currentPrefix = 'nd2';

  /// Formato de diciembre de 2026: `pbkdf2-sha256$<iteraciones>$<hash hex>`.
  static const String _pbkdf2Prefix = 'pbkdf2-sha256';

  /// Intentos fallidos permitidos antes de hacer esperar.
  static const int maxFailedAttempts = 5;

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
    if (password.length > InputLimits.password) {
      return 'Usa máximo ${InputLimits.password} caracteres.';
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
    final clean = email.trim().toLowerCase();
    if (clean.isEmpty) return 'Escribe tu correo.';
    if (clean.length > InputLimits.email || !_emailPattern.hasMatch(clean)) {
      return 'Ingresa un correo válido.';
    }
    return null;
  }

  static String? nameProblem(String name) {
    if (name.trim().isEmpty) return 'Ingresa tu nombre.';
    if (name.trim().length > InputLimits.name) {
      return 'El nombre admite máximo ${InputLimits.name} caracteres.';
    }
    return null;
  }

  String _generateSalt() => base64Encode(DataCipher.randomBytes(16));

  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static Uint8List _derive(List<int> master, String purpose) =>
      Uint8List.fromList(
        Hmac(sha256, master).convert(utf8.encode('nuevodia/$purpose')).bytes,
      );

  // ---------------------------------------------------------------------
  // Verificación de contraseñas (formatos actual y antiguos)
  // ---------------------------------------------------------------------

  /// Comprueba la contraseña contra lo guardado. Si el formato es el actual
  /// devuelve también la clave maestra, necesaria para abrir la clave de
  /// datos.
  Future<_Verification> _verify(
    String password,
    String salt,
    String stored,
  ) async {
    final parts = stored.split('\$');
    if (parts.length == 3 &&
        (parts[0] == _currentPrefix || parts[0] == _pbkdf2Prefix)) {
      final iterations = int.tryParse(parts[1]);
      if (iterations == null || iterations <= 0) {
        return const _Verification.failed();
      }
      final master = await pbkdf2Sha256(password, salt, iterations);
      if (parts[0] == _pbkdf2Prefix) {
        return _Verification(ok: _constantTimeEquals(_hex(master), parts[2]));
      }
      final ok = _constantTimeEquals(_hex(_derive(master, 'auth')), parts[2]);
      return ok
          ? _Verification(
              ok: true,
              master: Uint8List.fromList(master),
              iterations: iterations,
            )
          : const _Verification.failed();
    }
    // Formato original (un solo SHA-256). Solo se acepta para migrar.
    final legacy = sha256.convert(utf8.encode('$salt:$password')).toString();
    return _Verification(ok: _constantTimeEquals(legacy, stored));
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Guarda contraseña y clave de datos con una sal nueva.
  Future<void> _storeCredentials(
    DatabaseExecutor db,
    int userId,
    String password,
    DataCipher dataCipher,
  ) async {
    final salt = _generateSalt();
    final iterations = pbkdf2Iterations;
    final master = await pbkdf2Sha256(password, salt, iterations);
    final kek = DataCipher(_derive(master, 'kek'));
    await db.update(
      'users',
      {
        'password_hash':
            '$_currentPrefix\$$iterations\$${_hex(_derive(master, 'auth'))}',
        'salt': salt,
        'data_key': kek.encrypt(dataCipher.keyBytes, 'data_key'),
      },
      where: 'id = ?',
      whereArgs: [userId],
    );
  }

  DataCipher _openDataKey(Uint8List master, Object? wrapped) {
    if (wrapped is! Uint8List) throw const DecryptionException();
    final kek = DataCipher(_derive(master, 'kek'));
    return DataCipher(kek.decrypt(wrapped, 'data_key'));
  }

  // ---------------------------------------------------------------------
  // Registro e inicio de sesión
  // ---------------------------------------------------------------------

  /// Crea la cuenta y deja abierta su clave de datos.
  Future<int> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final passwordError = passwordProblem(password);
    if (passwordError != null) throw AppException(passwordError);
    return _create(
      name,
      email,
      (txn, userId, key) => _storeCredentials(txn, userId, password, key),
    );
  }

  /// Crea una cuenta que se abre con Google (ver `GoogleAccountService`).
  /// [saveAccess] guarda, en la misma transacción, la forma de abrirla: una
  /// cuenta sin contraseña ni conexión no se podría volver a abrir.
  Future<int> registerWithoutPassword({
    required String name,
    required String email,
    required Future<void> Function(Transaction txn, int userId, DataCipher key)
    saveAccess,
  }) => _create(name, email, saveAccess);

  Future<int> _create(
    String name,
    String email,
    Future<void> Function(Transaction txn, int userId, DataCipher key)
    saveAccess,
  ) async {
    final cleanEmail = email.trim().toLowerCase();

    final nameError = nameProblem(name);
    if (nameError != null) throw AppException(nameError);
    final emailError = emailProblem(cleanEmail);
    if (emailError != null) throw AppException(emailError);

    final db = await _helper.database;
    final existing = await db.query(
      'users',
      columns: ['id'],
      where: 'email = ?',
      whereArgs: [cleanEmail],
    );
    if (existing.isNotEmpty) {
      throw const AppException('Este correo ya está registrado.');
    }

    final cipher = DataCipher.random();
    late int userId;
    await db.transaction((txn) async {
      userId = await txn.insert('users', {
        'name': '',
        'email': cleanEmail,
        'password_hash': '',
        'salt': '',
        'created_at': _now().toIso8601String(),
      });
      await txn.update(
        'users',
        {
          'profile': cipher.encryptJson({'name': name.trim()}, 'users'),
        },
        where: 'id = ?',
        whereArgs: [userId],
      );
      await saveAccess(txn, userId, cipher);
    });
    DataVault.unlock(userId, cipher);
    return userId;
  }

  /// Devuelve el usuario si el correo y la contraseña son correctos, o
  /// `null` si no. Tras [maxFailedAttempts] fallos seguidos con el mismo
  /// correo lanza [TooManyAttemptsException], con esperas que se duplican.
  /// Los intentos se guardan en la base, así que recargar no los reinicia.
  Future<AppUser?> login({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final db = await _helper.database;

    final attempt = await db.query(
      'login_attempts',
      where: 'email = ?',
      whereArgs: [cleanEmail],
      limit: 1,
    );
    final lockedUntil = attempt.isEmpty
        ? null
        : DateTime.tryParse((attempt.first['locked_until'] as String?) ?? '');
    if (lockedUntil != null && _now().isBefore(lockedUntil)) {
      throw TooManyAttemptsException(lockedUntil.difference(_now()));
    }

    final users = await db.query(
      'users',
      where: 'email = ?',
      whereArgs: [cleanEmail],
      limit: 1,
    );

    if (users.isEmpty || password.length > InputLimits.password) {
      // Se calcula un hash igual de costoso para que el tiempo de respuesta
      // no revele si el correo tiene cuenta en este dispositivo.
      await pbkdf2Sha256(password, 'nuevodia-sin-cuenta', pbkdf2Iterations);
      await _registerFailure(db, cleanEmail, attempt);
      return null;
    }

    final user = users.first;
    final verification = await _verify(
      password,
      user['salt'] as String,
      user['password_hash'] as String,
    );
    if (!verification.ok) {
      await _registerFailure(db, cleanEmail, attempt);
      return null;
    }
    await db.delete(
      'login_attempts',
      where: 'email = ?',
      whereArgs: [cleanEmail],
    );

    final userId = user['id'] as int;
    final master = verification.master;
    final upToDate =
        master != null &&
        user['data_key'] != null &&
        verification.iterations! >= pbkdf2Iterations;

    late DataCipher cipher;
    if (upToDate) {
      cipher = _openDataKey(master, user['data_key']);
    } else {
      // Cuenta de una versión anterior, o con menos iteraciones de las
      // actuales: se vuelve a guardar la contraseña y, si hace falta, se
      // crea la clave de datos y se cifran los datos que estaban en claro.
      cipher = master != null && user['data_key'] != null
          ? _openDataKey(master, user['data_key'])
          : DataCipher.random();
      await db.transaction((txn) async {
        await _encryptLegacyRows(txn, userId, cipher);
        await _storeCredentials(txn, userId, password, cipher);
      });
    }
    DataVault.unlock(userId, cipher);
    return getUser(userId);
  }

  Future<void> _registerFailure(
    Database db,
    String email,
    List<Map<String, Object?>> previous,
  ) async {
    final failures =
        ((previous.isEmpty ? 0 : previous.first['failures'] as int?) ?? 0) + 1;
    String? lockedUntil;
    if (failures >= maxFailedAttempts) {
      // 30 s, 60 s, 120 s... hasta 15 minutos.
      final seconds = min(30 * pow(2, failures - maxFailedAttempts), 900);
      lockedUntil = _now()
          .add(Duration(seconds: seconds.toInt()))
          .toIso8601String();
    }
    await db.insert('login_attempts', {
      'email': email,
      'failures': failures,
      'locked_until': lockedUntil,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Cifra los datos que una versión anterior guardó en claro y vacía las
  /// columnas antiguas.
  static Future<void> _encryptLegacyRows(
    DatabaseExecutor txn,
    int userId,
    DataCipher cipher,
  ) async {
    Future<void> migrate(
      String table,
      Map<String, Object?> Function(Map<String, Object?> row) payload,
      Map<String, Object?> cleared,
    ) async {
      final rows = await txn.query(
        table,
        where: table == 'users'
            ? 'id = ? AND profile IS NULL'
            : 'user_id = ? AND data IS NULL',
        whereArgs: [userId],
      );
      for (final row in rows) {
        await txn.update(
          table,
          {
            table == 'users' ? 'profile' : 'data': cipher.encryptJson(
              payload(row),
              table,
            ),
            ...cleared,
          },
          where: 'id = ?',
          whereArgs: [row['id']],
        );
      }
    }

    double number(Object? value) => (value as num?)?.toDouble() ?? 0.0;

    await migrate('users', (r) => {'name': r['name']}, {'name': ''});
    await migrate(
      'monthly_income',
      (r) => {
        'description': r['description'] ?? '',
        'gross_income': number(r['gross_income']),
        'deductions': number(r['deductions']),
        'net_income': number(r['net_income']),
      },
      {'description': '', 'gross_income': 0, 'deductions': 0, 'net_income': 0},
    );
    await migrate(
      'movements',
      (r) => {
        'category': r['category'],
        'description': r['description'] ?? '',
        'amount': number(r['amount']),
      },
      {'category': '', 'description': null, 'amount': 0},
    );
    await migrate(
      'savings_goals',
      (r) => {
        'title': r['title'],
        'target_amount': number(r['target_amount']),
        'saved_amount': number(r['saved_amount']),
      },
      {'title': '', 'target_amount': 0, 'saved_amount': 0},
    );
    await migrate(
      'savings_contributions',
      (r) => {'amount': number(r['amount'])},
      {'amount': 0},
    );
  }

  /// Usuario por id. Requiere que su clave de datos esté abierta.
  Future<AppUser?> getUser(int userId) async {
    final db = await _helper.database;
    final users = await db.query(
      'users',
      columns: ['id', 'email', 'profile'],
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (users.isEmpty) return null;
    final profile = DataVault.cipherFor(userId)
        .decryptJson(users.first['profile'], 'users');
    return AppUser(
      id: userId,
      name: profile['name'] as String,
      email: users.first['email'] as String,
    );
  }

  Future<_Verification> _verifyUser(int userId, String password) async {
    final db = await _helper.database;
    final users = await db.query(
      'users',
      columns: ['salt', 'password_hash'],
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (users.isEmpty) return const _Verification.failed();
    return _verify(
      password,
      users.first['salt'] as String,
      users.first['password_hash'] as String,
    );
  }

  /// Las cuentas creadas con Google no tienen contraseña hasta que se crea.
  Future<bool> hasPassword(int userId) async {
    final db = await _helper.database;
    final users = await db.query(
      'users',
      columns: ['password_hash'],
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    return users.isNotEmpty && users.first['password_hash'] != '';
  }

  /// Comprueba la contraseña de un usuario ya autenticado (para acciones
  /// sensibles como cambiarla o borrar la cuenta).
  Future<bool> checkPassword({
    required int userId,
    required String password,
  }) async => (await _verifyUser(userId, password)).ok;

  /// Cambia la contraseña: la clave de datos se vuelve a envolver con la
  /// nueva (los datos no cambian) y se cierran las sesiones recordadas. Si
  /// la cuenta no tenía contraseña, la crea y no hace falta la actual.
  Future<void> changePassword({
    required int userId,
    String? currentPassword,
    required String newPassword,
  }) async {
    if (await hasPassword(userId) &&
        !await checkPassword(userId: userId, password: currentPassword ?? '')) {
      throw const AppException('La contraseña actual no es correcta.');
    }
    final problem = passwordProblem(newPassword);
    if (problem != null) throw AppException(problem);
    final cipher = DataVault.cipherFor(userId);
    final db = await _helper.database;
    await db.transaction((txn) async {
      await _storeCredentials(txn, userId, newPassword, cipher);
      await txn.delete('sessions', where: 'user_id = ?', whereArgs: [userId]);
    });
  }

  /// Borra la cuenta y todos sus datos. Si no tiene contraseña, la interfaz
  /// confirma antes con la huella o con Google.
  Future<void> deleteAccount({required int userId, String? password}) async {
    if (await hasPassword(userId) &&
        !await checkPassword(userId: userId, password: password ?? '')) {
      throw const AppException('La contraseña no es correcta.');
    }
    final db = await _helper.database;
    await db.transaction((txn) async {
      for (final table in [
        'sessions',
        'google_links',
        'savings_contributions',
        'monthly_income',
        'movements',
        'savings_goals',
      ]) {
        await txn.delete(table, where: 'user_id = ?', whereArgs: [userId]);
      }
      await txn.delete('users', where: 'id = ?', whereArgs: [userId]);
    });
    DataVault.lock(userId);
  }
}

class _Verification {
  const _Verification({required this.ok, this.master, this.iterations});

  const _Verification.failed() : this(ok: false);

  final bool ok;

  /// Clave maestra; solo con el formato actual.
  final Uint8List? master;
  final int? iterations;
}
