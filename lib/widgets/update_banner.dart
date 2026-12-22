import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/update_service.dart';

/// Avisa en Inicio cuando hay una versión nueva del APK.
class UpdateBanner extends StatefulWidget {
  const UpdateBanner({super.key});

  @override
  State<UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends State<UpdateBanner> {
  static const Duration _interval = Duration(hours: 12);

  // Compartidos: la lista de Inicio puede crear este aviso varias veces.
  static DateTime? _checkedAt;
  static AppUpdate? _update;
  static bool _dismissed = false;

  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (!UpdateService.isSupported) return;
    final last = _checkedAt;
    if (last != null && DateTime.now().difference(last) < _interval) return;
    _checkedAt = DateTime.now();
    final AppUpdate? update;
    try {
      update = await UpdateService().check();
    } catch (_) {
      // Sin internet no se avisa nada; se intenta de nuevo al volver a Inicio.
      _checkedAt = null;
      return;
    }
    if (update == null) return;
    _update = update;
    _dismissed = false;
    if (mounted) setState(() {});
  }

  Future<void> _download(AppUpdate update) async {
    var opened = false;
    try {
      opened = await launchUrl(
        update.apk,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
    if (mounted) setState(() => _failed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final update = _update;
    if (update == null || _dismissed) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hay una versión nueva: ${update.version}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              _failed
                  ? 'No se pudo abrir la descarga. Revisa que tengas un '
                        'navegador instalado.'
                  : 'Se descarga en el navegador. Ábrela y toca Instalar: tus '
                        'datos se conservan.',
            ),
            Align(
              alignment: Alignment.centerRight,
              child: OverflowBar(
                children: [
                  TextButton(
                    onPressed: () => setState(() => _dismissed = true),
                    child: const Text('Ahora no'),
                  ),
                  TextButton(
                    onPressed: () => _download(update),
                    child: const Text('Actualizar'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
