/// Abrir desde la app otra pantalla del teléfono (elegir un archivo, enviar
/// el respaldo) también la saca de la vista. Mientras tanto no se bloquea al
/// salir, aunque el límite de tiempo sin uso sigue contando.
abstract final class ExternalActivity {
  static int _running = 0;

  static bool get isRunning => _running > 0;

  static Future<T> run<T>(Future<T> Function() open) async {
    _running++;
    try {
      return await open();
    } finally {
      _running--;
    }
  }
}
