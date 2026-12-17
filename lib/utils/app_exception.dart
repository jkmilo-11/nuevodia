/// Error pensado para mostrarse tal cual al usuario (validaciones y
/// situaciones esperadas). Cualquier otro error se muestra con un mensaje
/// genérico para no revelar detalles internos (ver `friendlyError`).
class AppException implements Exception {
  const AppException(this.message);

  final String message;

  @override
  String toString() => message;
}
