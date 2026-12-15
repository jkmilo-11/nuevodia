import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';
import '../services/data_export_service.dart';
import '../utils/error_message.dart';
import '../utils/file_saver/file_saver.dart';
import '../widgets/text_controllers_scope.dart';

/// Perfil: dónde se guardan los datos, respaldo y borrado de la cuenta.
class ProfileScreen extends StatefulWidget {
  final Map<String, dynamic> user;

  const ProfileScreen({super.key, required this.user});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final AuthService _auth = AuthService();
  bool _exporting = false;

  int get _userId => widget.user['id'] as int;

  void _showMessage(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final csv = await DataExportService().buildCsv(_userId);
      final today = DateTime.now().toIso8601String().split('T').first;
      final result = await saveTextFile('nuevodia-respaldo-$today.csv', csv);
      if (!mounted) return;
      _showMessage(
        result == FileSaveResult.downloaded
            ? 'Descargamos tu respaldo en un archivo CSV.'
            : 'Copiamos tu respaldo (CSV) al portapapeles.',
      );
    } catch (e) {
      if (!mounted) return;
      _showMessage('No se pudo exportar: ${friendlyError(e)}');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _deleteAccount() async {
    final password = await showDialog<String>(
      context: context,
      builder: (dialogContext) => TextControllersScope(
        initialTexts: const [''],
        builder: (context, controllers) => AlertDialog(
          title: const Text('Borrar mi cuenta'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Se borrarán tu cuenta, tus ingresos, gastos y metas de este '
                'dispositivo. No se puede deshacer. Si quieres conservarlos, '
                'exporta un respaldo antes.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controllers.single,
                obscureText: true,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Escribe tu contraseña para confirmar',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () =>
                  Navigator.pop(dialogContext, controllers.single.text),
              child: const Text('Borrar todo'),
            ),
          ],
        ),
      ),
    );

    if (password == null || password.isEmpty || !mounted) return;

    try {
      await _auth.deleteAccount(userId: _userId, password: password);
      // Si el correo estaba recordado en este dispositivo, se olvida.
      const storage = FlutterSecureStorage();
      try {
        final remembered = await storage.read(key: 'remembered_login_email');
        if (remembered == widget.user['email']) {
          await storage.delete(key: 'remembered_login_email');
        }
      } catch (_) {
        // El almacenamiento seguro es opcional; la cuenta ya se borró.
      }
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
    } catch (e) {
      if (!mounted) return;
      _showMessage(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Mi perfil')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              child: Text(
                (widget.user['name'] as String).characters.first.toUpperCase(),
              ),
            ),
            title: Text(
              widget.user['name'] as String,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(widget.user['email'] as String),
          ),
          const SizedBox(height: 16),
          const DataLocationNotice(),
          const SizedBox(height: 24),
          Text('Tus datos', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.download_outlined),
              title: const Text('Exportar respaldo (CSV)'),
              subtitle: const Text(
                'Ingresos, gastos y metas en un archivo que puedes abrir en '
                'Excel o guardar como copia de seguridad.',
              ),
              trailing: _exporting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
              onTap: _exporting ? null : _export,
            ),
          ),
          Card(
            child: ListTile(
              leading: Icon(
                Icons.delete_forever_outlined,
                color: theme.colorScheme.error,
              ),
              title: Text(
                'Borrar mi cuenta y mis datos',
                style: TextStyle(color: theme.colorScheme.error),
              ),
              subtitle: const Text('Elimina todo de este dispositivo.'),
              onTap: _deleteAccount,
            ),
          ),
        ],
      ),
    );
  }
}

/// Explica con claridad dónde se guardan los datos y qué los protege.
class DataLocationNotice extends StatelessWidget {
  const DataLocationNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 20,
            color: scheme.onSecondaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Tus datos se guardan solo en este dispositivo (en la web, '
              'dentro de este navegador). No se envían a ningún servidor. '
              'La contraseña evita que otras cuentas de la app los vean, '
              'pero no los cifra: quien use este equipo podría leerlos. '
              'Si borras los datos del navegador se pierden, así que '
              'exporta un respaldo de vez en cuando.',
              style: TextStyle(
                fontSize: 13,
                color: scheme.onSecondaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
