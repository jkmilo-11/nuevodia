import 'app_exception.dart';

/// Longitudes máximas de los textos que escribe el usuario. Se usan en los
/// formularios (maxLength) y se vuelven a comprobar en los servicios, para
/// no depender solo de la interfaz.
abstract final class InputLimits {
  static const int name = 60;
  static const int email = 254;
  static const int description = 120;
  static const int goalTitle = 60;

  /// Las contraseñas muy largas solo sirven para hacer lento el hash.
  static const int password = 128;

  static final RegExp _month = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');

  /// Lanza [AppException] si [value] pasa de [max] caracteres.
  static void check(String value, int max, String field) {
    if (value.length > max) {
      throw AppException('$field admite máximo $max caracteres.');
    }
  }

  /// Comprueba que [month] tenga el formato `AAAA-MM`.
  static void checkMonth(String month) {
    if (!_month.hasMatch(month)) {
      throw const AppException('El mes no es válido.');
    }
  }
}
