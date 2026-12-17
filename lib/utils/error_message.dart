import 'app_exception.dart';

/// Mensaje para errores que no son de validación: no se muestra el texto
/// técnico (por ejemplo, de SQLite o del navegador).
const String genericErrorMessage =
    'Ocurrió un error inesperado. Intenta de nuevo.';

/// Convierte una excepción en un mensaje legible para el usuario. Solo los
/// errores pensados para el usuario ([AppException] y las validaciones con
/// [ArgumentError]) muestran su texto; los demás, un mensaje genérico.
String friendlyError(Object error) {
  if (error is AppException) return error.message;
  if (error is ArgumentError && error.message is String) {
    return error.message as String;
  }
  return genericErrorMessage;
}
