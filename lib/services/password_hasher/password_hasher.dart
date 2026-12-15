import 'password_hasher_io.dart'
    if (dart.library.js_interop) 'password_hasher_web.dart'
    as impl;

/// Calcula PBKDF2-HMAC-SHA256 sin bloquear la interfaz.
///
/// En móvil y escritorio corre en otro isolate; en web usa la API
/// criptográfica del navegador, que es nativa y mucho más rápida que
/// hacerlo en JavaScript. Ambos dan exactamente el mismo resultado.
Future<List<int>> pbkdf2Sha256(String password, String salt, int iterations) =>
    impl.pbkdf2Sha256(password, salt, iterations);
