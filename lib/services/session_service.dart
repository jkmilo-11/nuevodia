import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Recuerda la sesión iniciada en este dispositivo durante [duration], para
/// no pedir la contraseña cada vez que se abre o recarga la app. También
/// guarda el correo (nunca la contraseña) si el usuario pide recordarlo.
class SessionService {
  SessionService({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const Duration duration = Duration(days: 30);
  static const String _key = 'nuevodia_session';
  static const String _emailKey = 'remembered_login_email';

  // Versiones anteriores guardaban la contraseña en texto plano con esta
  // clave. Ya no se guarda; solo se borra si existe.
  static const String _legacyPasswordKey = 'remembered_login_password';

  final FlutterSecureStorage _storage;

  Future<void> save(int userId) async {
    final expiresAt = DateTime.now().add(duration).toIso8601String();
    await _storage.write(
      key: _key,
      value: jsonEncode({'userId': userId, 'expiresAt': expiresAt}),
    );
  }

  /// Id del usuario con sesión vigente, o `null`.
  Future<int?> restore() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final expiresAt = DateTime.parse(data['expiresAt'] as String);
      if (DateTime.now().isAfter(expiresAt)) {
        await clear();
        return null;
      }
      return data['userId'] as int;
    } catch (_) {
      // Una sesión ilegible se descarta: solo hay que volver a entrar.
      return null;
    }
  }

  Future<void> clear() async {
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
