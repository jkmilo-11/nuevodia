/// Datos públicos para entrar con Google. No son secretos: el "secreto del
/// cliente" de Google y las claves secretas de Supabase nunca van en la app.
abstract final class AppConfig {
  static final Uri privacyPolicy = Uri.parse(
    'https://jkmilo-11.github.io/nuevodia/privacidad.html',
  );

  static const String supabaseUrl = 'https://hkdqyyloyuszpllrkcki.supabase.co';
  static const String supabasePublishableKey =
      'sb_publishable_YYyXqvimJ75ktnHkcb3SPw_y30O8P_B';

  /// Id del cliente "Aplicación web" en Google Cloud. Vacío: la app no
  /// ofrece entrar con Google.
  static const String googleWebClientId =
      '653156437360-b9cdvom1k7mr7iei1t42kt4gj14q0mie.apps.googleusercontent.com';
}
