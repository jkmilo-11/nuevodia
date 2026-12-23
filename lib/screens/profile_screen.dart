import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/auth_service.dart';
import '../services/balance_service.dart';
import '../services/crypto/data_vault.dart';
import '../services/data_export_service.dart';
import '../services/data_import_service.dart';
import '../services/device_auth.dart';
import '../services/google_account_service.dart';
import '../services/google_auth.dart';
import '../services/session_service.dart';
import '../state/app_state.dart';
import '../utils/error_message.dart';
import '../utils/external_activity.dart';
import '../utils/file_saver/file_saver.dart';
import '../widgets/common.dart';
import '../widgets/forms/form_shell.dart';
import '../widgets/forms/opening_balance_form.dart';
import '../widgets/import_preview_dialog.dart';
import '../widgets/text_controllers_scope.dart';

/// Perfil: dónde se guardan los datos, respaldo, contraseña, cerrar sesión
/// y borrado de la cuenta.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _exporting = false;

  /// `null` si el teléfono no tiene huella ni PIN (o en la web).
  bool? _quickUnlock;
  bool _importing = false;
  bool _hasPassword = true;
  bool _googleLinked = false;

  @override
  void initState() {
    super.initState();
    _loadQuickUnlock();
    _loadAccess();
  }

  Future<void> _loadAccess() async {
    final userId = AppScope.read(context).currentUser.id;
    final hasPassword = await AuthService().hasPassword(userId);
    final linked = await GoogleAccountService().isLinked(userId);
    if (!mounted) return;
    setState(() {
      _hasPassword = hasPassword;
      _googleLinked = linked;
    });
  }

  Future<void> _linkGoogle() async {
    final userId = AppScope.read(context).currentUser.id;
    try {
      final identity = await GoogleAuth.instance.signIn();
      if (identity == null) return;
      await GoogleAccountService().link(userId, identity);
      await _loadAccess();
      if (mounted) {
        showAppMessage(context, 'Ya puedes entrar con ${identity.email}.');
      }
    } catch (e) {
      if (mounted) showAppMessage(context, friendlyError(e));
    }
  }

  /// Confirma que es la persona, en una cuenta sin contraseña.
  Future<bool> _confirmIdentity(int userId) async {
    if (await DeviceAuth.instance.isAvailable()) {
      return ExternalActivity.run(DeviceAuth.instance.authenticate);
    }
    final identity = await GoogleAuth.instance.signIn();
    if (identity == null) return false;
    final user = await GoogleAccountService().open(identity);
    if (user?.id == userId) return true;
    if (user != null) DataVault.lock(user.id);
    if (mounted) {
      showAppMessage(
        context,
        'Esa no es la cuenta de Google con la que entras.',
      );
    }
    return false;
  }

  Future<void> _loadQuickUnlock() async {
    if (!await DeviceAuth.instance.isAvailable()) return;
    final saved = await SessionService().hasSavedSession();
    if (mounted) setState(() => _quickUnlock = saved);
  }

  Future<void> _setQuickUnlock(bool enabled) async {
    final userId = AppScope.read(context).currentUser.id;
    try {
      if (enabled) {
        await SessionService().save(userId);
      } else {
        await SessionService().clear();
      }
      if (mounted) setState(() => _quickUnlock = enabled);
    } catch (e) {
      if (mounted) showAppMessage(context, friendlyError(e));
    }
  }

  Future<void> _export() async {
    final app = AppScope.read(context);
    setState(() => _exporting = true);
    try {
      final csv = await DataExportService().buildCsv(app.currentUser.id);
      final today = DateTime.now().toIso8601String().split('T').first;
      final result = await saveCsvFile(
        'nuevodia-respaldo-$today.csv',
        csv,
        subject: 'Respaldo de NuevoDia ($today)',
      );
      // En el teléfono, la app de correo ya muestra si se envió.
      if (mounted && result == FileSaveResult.downloaded) {
        showAppMessage(context, 'Descargamos tu respaldo en un archivo CSV.');
      }
    } catch (e) {
      if (mounted) {
        showAppMessage(
          context,
          'No se pudo crear el respaldo: ${friendlyError(e)}',
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _import() async {
    final app = AppScope.read(context);
    final userId = app.currentUser.id;
    setState(() => _importing = true);
    try {
      final csv = await pickTextFile(maxBytes: DataImportService.maxBytes);
      if (csv == null || !mounted) return;
      final service = DataImportService();
      final plan = await service.read(userId, csv);
      if (!mounted) return;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (_) => ImportPreviewDialog(plan: plan),
      );
      if (accepted != true) return;
      await service.apply(userId, plan);
      app.dataChanged();
      if (mounted) showAppMessage(context, 'Respaldo importado.');
    } catch (e) {
      if (mounted) {
        showAppMessage(context, 'No se pudo importar: ${friendlyError(e)}');
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _setOpeningBalance() async {
    final app = AppScope.read(context);
    try {
      final current = await BalanceService().getOpeningBalance(
        app.currentUser.id,
      );
      if (!mounted) return;
      final saved = await showFormSheet<bool>(
        context,
        OpeningBalanceForm(current: current),
      );
      if (saved == true && mounted) {
        showAppMessage(context, 'Saldo inicial guardado.');
      }
    } catch (e) {
      if (mounted) showAppMessage(context, friendlyError(e));
    }
  }

  Future<void> _changePassword() async {
    final saved = await showFormSheet<bool>(
      context,
      ChangePasswordForm(hasPassword: _hasPassword),
    );
    if (saved == true && mounted) {
      showAppMessage(context, 'Contraseña guardada.');
      _loadAccess();
    }
  }

  Future<void> _signOut() async {
    final app = AppScope.read(context);
    await SessionService().clear();
    if (!mounted) return;
    Navigator.popUntil(context, (route) => route.isFirst);
    app.signOut();
  }

  Future<void> _openPrivacyPolicy() async {
    var opened = false;
    try {
      opened = await launchUrl(
        AppConfig.privacyPolicy,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
    if (!opened && mounted) {
      showAppMessage(context, 'No se pudo abrir la página.');
    }
  }

  Future<void> _deleteAccount() async {
    // Se consulta aquí: lo que muestra la pantalla puede no haber cargado.
    final bool hasPassword;
    try {
      hasPassword = await AuthService().hasPassword(
        AppScope.read(context).currentUser.id,
      );
    } catch (e) {
      if (mounted) showAppMessage(context, friendlyError(e));
      return;
    }
    if (!mounted) return;
    final password = await showDialog<String>(
      context: context,
      builder: (dialogContext) => TextControllersScope(
        initialTexts: const [''],
        builder: (context, controllers) {
          void confirm() =>
              Navigator.pop(dialogContext, controllers.single.text);
          return AlertDialog(
            title: const Text('Borrar mi cuenta'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Se borrarán tu cuenta, tus ingresos, gastos y metas de '
                  'este dispositivo. No se puede deshacer. Si quieres '
                  'conservarlos, guarda un respaldo antes.',
                ),
                if (hasPassword) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: controllers.single,
                    obscureText: true,
                    autofocus: true,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => confirm(),
                    decoration: const InputDecoration(
                      labelText: 'Escribe tu contraseña para confirmar',
                    ),
                  ),
                ],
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
                onPressed: confirm,
                child: const Text('Borrar todo'),
              ),
            ],
          );
        },
      ),
    );

    if (password == null || (hasPassword && password.isEmpty) || !mounted) {
      return;
    }

    final app = AppScope.read(context);
    final user = app.currentUser;
    try {
      if (!hasPassword && !await _confirmIdentity(user.id)) return;
      await AuthService().deleteAccount(userId: user.id, password: password);
      await GoogleAccountService().forget(user.id);
      final session = SessionService();
      await session.clear();
      await session.forgetEmail(user.email);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.popUntil(context, (route) => route.isFirst);
      app.signOut();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        const SnackBar(content: Text('Tu cuenta y tus datos se borraron.')),
      );
    } catch (e) {
      if (mounted) showAppMessage(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = AppScope.of(context).user;
    if (user == null) return const Scaffold();

    return Scaffold(
      appBar: AppBar(title: const Text('Mi perfil')),
      body: AppListView(
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              child: Text(user.name.characters.first.toUpperCase()),
            ),
            title: Text(
              user.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(user.email),
          ),
          const SizedBox(height: 16),
          const DataLocationNotice(),
          const SizedBox(height: 24),
          Text('Tus datos', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.account_balance_wallet_outlined),
                  title: const Text('Saldo inicial'),
                  subtitle: const Text(
                    'El dinero que tenías antes de empezar a registrar.',
                  ),
                  onTap: _setOpeningBalance,
                ),
                ListTile(
                  leading: const Icon(
                    kIsWeb ? Icons.download_outlined : Icons.outgoing_mail,
                  ),
                  title: const Text(
                    kIsWeb ? 'Descargar respaldo' : 'Enviar respaldo al correo',
                  ),
                  subtitle: const Text(
                    'Un archivo CSV con todos tus movimientos y metas, para '
                    'recuperarlos en otro dispositivo o abrirlo en Excel. No '
                    'va cifrado: guárdalo solo donde tú lo puedas ver.',
                  ),
                  trailing: _exporting ? const _SmallProgress() : null,
                  onTap: _exporting ? null : _export,
                ),
                ListTile(
                  leading: const Icon(Icons.upload_file_outlined),
                  title: const Text('Importar respaldo'),
                  subtitle: const Text(
                    'Carga un CSV de NuevoDia. Agrega lo que falta sin borrar '
                    'ni repetir lo que ya tienes.',
                  ),
                  trailing: _importing ? const _SmallProgress() : null,
                  onTap: _importing ? null : _import,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Cuenta', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                if (_quickUnlock case final enabled?)
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint),
                    title: const Text('Entrar con huella o PIN'),
                    subtitle: const Text(
                      'La app se bloquea al salir o tras 5 minutos sin uso.',
                    ),
                    value: enabled,
                    onChanged: _setQuickUnlock,
                  ),
                ListTile(
                  leading: const Icon(Icons.password_outlined),
                  title: Text(
                    _hasPassword ? 'Cambiar contraseña' : 'Crear contraseña',
                  ),
                  subtitle: _hasPassword
                      ? null
                      : const Text('Para entrar también sin internet.'),
                  onTap: _changePassword,
                ),
                if (_googleLinked)
                  const ListTile(
                    leading: Icon(Icons.check_circle_outline),
                    title: Text('Google conectado'),
                    subtitle: Text('Puedes entrar con tu cuenta de Google.'),
                  )
                else if (GoogleAuth.instance.isAvailable)
                  ListTile(
                    leading: const Icon(Icons.link),
                    title: const Text('Conectar Google'),
                    subtitle: const Text(
                      'Para entrar sin escribir la contraseña.',
                    ),
                    onTap: _linkGoogle,
                  ),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Cerrar sesión'),
                  subtitle: const Text(
                    'Tus datos se quedan guardados en este dispositivo.',
                  ),
                  onTap: _signOut,
                ),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('Política de privacidad'),
                  onTap: _openPrivacyPolicy,
                ),
              ],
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

class _SmallProgress extends StatelessWidget {
  const _SmallProgress();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 20,
    height: 20,
    child: CircularProgressIndicator(strokeWidth: 2),
  );
}

/// Formulario para cambiar la contraseña. Se cierra con `true` si se guardó.
class ChangePasswordForm extends StatefulWidget {
  const ChangePasswordForm({super.key, this.hasPassword = true});

  /// Sin contraseña (cuenta creada con Google) solo se pide la nueva.
  final bool hasPassword;

  @override
  State<ChangePasswordForm> createState() => _ChangePasswordFormState();
}

class _ChangePasswordFormState extends State<ChangePasswordForm> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // El teclado (Enter/Listo) puede enviar aunque el botón esté desactivado.
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final app = AppScope.read(context);
    try {
      await AuthService().changePassword(
        userId: app.currentUser.id,
        currentPassword: _current.text,
        newPassword: _new.text,
      );
      // Cambiar la contraseña cierra las sesiones recordadas; si este
      // dispositivo tenía una, se crea otra para no sacar al usuario.
      final session = SessionService();
      if (await session.hasSavedSession()) {
        await session.save(app.currentUser.id);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormShell(
      formKey: _formKey,
      title: widget.hasPassword ? 'Cambiar contraseña' : 'Crear contraseña',
      submitLabel: 'Guardar contraseña',
      saving: _saving,
      onSubmit: _submit,
      error: _error,
      children: [
        if (widget.hasPassword)
          TextFormField(
            controller: _current,
            obscureText: true,
            autofocus: true,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.password],
            decoration: const InputDecoration(labelText: 'Contraseña actual'),
            validator: (v) =>
                (v ?? '').isEmpty ? 'Escribe tu contraseña actual.' : null,
          ),
        TextFormField(
          controller: _new,
          obscureText: true,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.newPassword],
          decoration: const InputDecoration(
            labelText: 'Contraseña nueva',
            helperText: 'Mínimo 8 caracteres, con letras y números.',
          ),
          validator: (v) => AuthService.passwordProblem(v ?? ''),
        ),
        TextFormField(
          controller: _confirm,
          obscureText: true,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          autofillHints: const [AutofillHints.newPassword],
          decoration: const InputDecoration(
            labelText: 'Repite la contraseña nueva',
          ),
          validator: (v) =>
              v != _new.text ? 'Las contraseñas no coinciden.' : null,
        ),
      ],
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
              'dentro de este navegador). No se envían a ningún servidor; si '
              'entras con Google, solo se confirma quién eres. '
              'Se guardan cifrados con una clave que se abre con tu '
              'contraseña o, si lo activas, con la huella o el PIN del '
              'teléfono. Si olvidas la contraseña puedes perderlos, y si '
              'borras los datos del navegador se pierden, así que '
              'guarda un respaldo de vez en cuando.',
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
