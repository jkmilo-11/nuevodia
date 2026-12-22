import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

/// Huella, rostro o PIN del teléfono, para volver a entrar sin escribir la
/// contraseña. No existe en la web.
class DeviceAuth {
  const DeviceAuth();

  /// Las pruebas la cambian por una simulada.
  static DeviceAuth instance = const DeviceAuth();

  /// El teléfono tiene huella, rostro o PIN configurado.
  Future<bool> isAvailable() async {
    if (kIsWeb) return false;
    try {
      return await LocalAuthentication().isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// Pide la huella (o el PIN del teléfono). `false` si se cancela o falla:
  /// siempre queda la contraseña.
  Future<bool> authenticate() async {
    try {
      return await LocalAuthentication().authenticate(
        localizedReason: 'Confirma que eres tú para ver tu dinero',
        // Pasar al PIN del teléfono puede sacar la app de la pantalla.
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}
