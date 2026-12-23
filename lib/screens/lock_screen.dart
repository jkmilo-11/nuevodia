import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';
import '../services/device_auth.dart';
import '../services/google_account_service.dart';
import '../services/google_auth.dart';
import '../services/crypto/data_vault.dart';
import '../services/session_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/error_message.dart';
import '../utils/input_limits.dart';
import '../widgets/google_button.dart';

/// Pone la pantalla de bloqueo encima de toda la app, incluidos los
/// formularios abiertos: al desbloquear, siguen con lo que se había escrito.
class LockOverlay extends StatelessWidget {
  const LockOverlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final locked = AppScope.of(context).locked;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: locked,
          child: ExcludeFocus(
            excluding: locked,
            child: Offstage(offstage: locked, child: child),
          ),
        ),
        // Su propio navegador: los campos de texto lo necesitan y no deben
        // usar el de la app, que está debajo.
        if (locked)
          HeroControllerScope.none(
            child: Navigator(
              onGenerateRoute: (_) =>
                  MaterialPageRoute(builder: (_) => const LockScreen()),
            ),
          ),
      ],
    );
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _session = SessionService();
  final _password = TextEditingController();
  late final AppLifecycleListener _lifecycle;

  /// Se puede entrar con la huella o el PIN del teléfono.
  bool _quickUnlock = false;

  /// Las cuentas creadas con Google pueden no tener contraseña.
  bool _hasPassword = true;
  bool _google = false;
  bool _asked = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _askOnce);
    _prepare();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _prepare() async {
    final userId = AppScope.read(context).currentUser.id;
    final hasPassword = await AuthService().hasPassword(userId);
    final google =
        GoogleAuth.instance.isAvailable &&
        await GoogleAccountService().isLinked(userId);
    final quick =
        await DeviceAuth.instance.isAvailable() &&
        await _session.hasSavedSession();
    if (!mounted) return;
    setState(() {
      _quickUnlock = quick;
      _hasPassword = hasPassword;
      _google = google;
    });
    _askOnce();
  }

  /// Pide la huella sola una vez, cuando la app está a la vista. Si se
  /// cancela, queda el botón.
  void _askOnce() {
    final state = WidgetsBinding.instance.lifecycleState;
    if (!_quickUnlock || _asked) return;
    if (state != null && state != AppLifecycleState.resumed) return;
    _asked = true;
    _unlockWithDevice();
  }

  Future<void> _run(Future<String?> Function() unlock) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      error = await unlock();
    } catch (e) {
      error = friendlyError(e);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  Future<void> _unlockWithDevice() => _run(() async {
    final app = AppScope.read(context);
    if (!await DeviceAuth.instance.authenticate()) return null;
    final user = await _session.restore();
    if (user?.id != app.user?.id) {
      return 'Por seguridad, escribe tu contraseña esta vez.';
    }
    app.unlock();
    return null;
  });

  Future<void> _unlockWithPassword() => _run(() async {
    if (_password.text.isEmpty) return 'Escribe tu contraseña.';
    final app = AppScope.read(context);
    final user = await AuthService().login(
      email: app.currentUser.email,
      password: _password.text,
    );
    if (user == null) return 'La contraseña no es correcta.';
    await _renew(user.id);
    app.unlock();
    return null;
  });

  Future<void> _unlockWithGoogle() => _run(() async {
    final app = AppScope.read(context);
    final identity = await GoogleAuth.instance.signIn();
    if (identity == null) return null;
    final user = await GoogleAccountService().open(identity);
    if (user?.id != app.user?.id) {
      if (user != null) DataVault.lock(user.id);
      return 'Esa no es la cuenta de Google con la que entras.';
    }
    await _renew(user!.id);
    app.unlock();
    return null;
  });

  /// La sesión guardada vence a los 30 días: se renueva al entrar sin ella.
  Future<void> _renew(int userId) async {
    if (_quickUnlock) await _session.save(userId);
  }

  Future<void> _signOut() async {
    final app = AppScope.read(context);
    await _session.clear();
    app.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).user;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.lock_outline,
                    size: 56,
                    color: AppColors.brand,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'NuevoDia está bloqueada',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Hola, ${user?.firstName ?? ''}. Entra para seguir donde '
                    'ibas.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 28),
                  if (_quickUnlock) ...[
                    SizedBox(
                      height: 50,
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _unlockWithDevice,
                        icon: const Icon(Icons.fingerprint),
                        label: const Text('Entrar con huella o PIN'),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                  if (_hasPassword)
                    TextField(
                      controller: _password,
                      enabled: !_busy,
                      obscureText: true,
                      maxLength: InputLimits.password,
                      autofillHints: const [AutofillHints.password],
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _unlockWithPassword(),
                      decoration: const InputDecoration(
                        labelText: 'Contraseña',
                        prefixIcon: Icon(Icons.key_outlined),
                        counterText: '',
                      ),
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: TextStyle(color: scheme.error),
                      ),
                    ),
                  ],
                  if (_hasPassword) ...[
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        onPressed: _busy ? null : _unlockWithPassword,
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Entrar con contraseña'),
                      ),
                    ),
                  ],
                  if (_google) ...[
                    const SizedBox(height: 10),
                    GoogleButton(onPressed: _busy ? null : _unlockWithGoogle),
                  ],
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: _busy ? null : _signOut,
                    child: const Text('Cerrar sesión'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
