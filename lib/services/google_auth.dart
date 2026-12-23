import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../utils/app_exception.dart';
import '../utils/external_activity.dart';
import 'crypto/data_cipher.dart';

/// Persona confirmada por Google y Supabase.
typedef GoogleIdentity = ({String id, String email, String name});

/// Pregunta a Google quién es la persona y lo confirma con Supabase. Solo
/// sirve para identificarla: los ingresos, gastos y metas no se envían.
class GoogleAuth {
  const GoogleAuth();

  /// Las pruebas la cambian por una simulada.
  static GoogleAuth instance = const GoogleAuth();

  /// Google exige un solo `initialize` por ejecución, así que el nonce
  /// también es uno.
  static final String _nonce = base64Url.encode(DataCipher.randomBytes(32));
  static Future<void>? _initialized;

  /// Solo en Android: es donde la clave de los datos se puede guardar en un
  /// almacén protegido por el sistema.
  bool get isAvailable =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      AppConfig.googleWebClientId.isNotEmpty;

  /// Persona elegida, o `null` si canceló.
  Future<GoogleIdentity?> signIn() async {
    // Se usa la implementación de Android sin el paquete `google_sign_in`: su
    // parte web carga un script de Google en cada visita.
    final google = GoogleSignInPlatform.instance;
    final String? idToken;
    try {
      await (_initialized ??= google
          .init(
            InitParameters(
              serverClientId: AppConfig.googleWebClientId,
              nonce: sha256.convert(utf8.encode(_nonce)).toString(),
            ),
          )
          .onError((Object error, _) {
            _initialized = null;
            throw error;
          }));
      // El selector de cuentas es de Google: no cuenta como salir de la app.
      final account = await ExternalActivity.run(
        () => google.authenticate(const AuthenticateParameters()),
      );
      idToken = account.authenticationTokens.idToken;
      // Así la próxima vez se puede elegir otra cuenta.
      unawaited(google.signOut(const SignOutParams()).onError((_, _) {}));
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      throw const AppException(
        'No se pudo abrir Google. Revisa tu conexión e intenta de nuevo.',
      );
    }
    if (idToken == null) throw _rejected;
    return verify(idToken, nonce: _nonce);
  }

  static const _rejected = AppException(
    'No se pudo confirmar tu cuenta de Google. Intenta de nuevo.',
  );

  /// Supabase comprueba la firma del [idToken] y registra a la persona. Los
  /// tokens de su respuesta se descartan: la app no los necesita.
  @visibleForTesting
  static Future<GoogleIdentity> verify(
    String idToken, {
    required String nonce,
    http.Client? client,
  }) async {
    final connection = client ?? http.Client();
    final http.Response response;
    try {
      response = await connection
          .post(
            Uri.parse(
              '${AppConfig.supabaseUrl}/auth/v1/token?grant_type=id_token',
            ),
            headers: {
              'apikey': AppConfig.supabasePublishableKey,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'provider': 'google',
              'id_token': idToken,
              'nonce': nonce,
            }),
          )
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      throw const AppException(
        'No hay conexión para confirmar tu cuenta de Google.',
      );
    } finally {
      if (client == null) connection.close();
    }
    if (response.statusCode != 200) throw _rejected;
    try {
      final user =
          (jsonDecode(utf8.decode(response.bodyBytes)) as Map)['user'] as Map;
      final email = (user['email'] as String).trim().toLowerCase();
      final data = user['user_metadata'] as Map?;
      final name = ((data?['full_name'] ?? data?['name']) as String?)?.trim();
      return (
        id: user['id'] as String,
        email: email,
        name: name == null || name.isEmpty ? email.split('@').first : name,
      );
    } catch (_) {
      throw _rejected;
    }
  }
}
