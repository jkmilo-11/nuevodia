import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'error_message.dart';

/// Permite mostrar avisos sin tener una pantalla a mano.
final GlobalKey<ScaffoldMessengerState> appMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

DateTime? _lastNotice;

/// Avisa de un error que ninguna pantalla manejó. Varios seguidos se avisan
/// una sola vez.
void _notify() {
  final now = DateTime.now();
  final last = _lastNotice;
  if (last != null && now.difference(last) < const Duration(seconds: 10)) {
    return;
  }
  _lastNotice = now;
  appMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text(genericErrorMessage)));
}

/// Captura los errores que ninguna pantalla manejó, para que la app siga
/// abierta y avise en vez de quedarse en blanco.
void installErrorHandlers() {
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Error sin manejar: $error\n$stack');
    _notify();
    return true;
  };
  // En desarrollo se conserva la pantalla roja de Flutter, con el detalle.
  if (kReleaseMode) {
    ErrorWidget.builder = (_) => const _BrokenWidgetNotice();
  }
}

/// Reemplaza la parte de la pantalla que no se pudo dibujar.
class _BrokenWidgetNotice extends StatelessWidget {
  const _BrokenWidgetNotice();

  @override
  Widget build(BuildContext context) {
    return const Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'No se pudo mostrar esta parte. Tus datos siguen guardados: cierra '
          'la app y vuelve a abrirla.',
          style: TextStyle(color: Color(0xFF5F6368), fontSize: 14),
        ),
      ),
    );
  }
}
