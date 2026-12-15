/// Convierte una excepción en un mensaje legible para el usuario, sin los
/// prefijos técnicos de Dart ("Exception: ", "Invalid argument(s): ").
String friendlyError(Object error) {
  if (error is ArgumentError && error.message != null) {
    return '${error.message}';
  }
  return error
      .toString()
      .replaceFirst('Exception: ', '')
      .replaceFirst('Invalid argument(s): ', '');
}
