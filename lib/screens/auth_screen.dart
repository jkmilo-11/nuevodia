import 'package:material_ui/material_ui.dart';

import '../models/user.dart';
import '../services/auth_service.dart';
import '../services/device_auth.dart';
import '../services/google_account_service.dart';
import '../services/google_auth.dart';
import '../services/session_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/error_message.dart';
import '../utils/input_limits.dart';
import '../widgets/google_button.dart';
import '../widgets/text_controllers_scope.dart';
import 'profile_screen.dart' show DataLocationNotice;

/// Inicio de sesión y registro.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _session = SessionService();
  final AuthService _auth = AuthService();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _isRegister = false;
  bool _loading = false;
  bool _obscurePassword = true;
  bool _rememberEmail = true;

  /// El teléfono tiene huella o PIN para volver a entrar.
  bool _deviceAuth = false;

  /// Hay una sesión guardada que se abre con la huella o el PIN.
  bool _canQuickEnter = false;

  /// Entrar con la huella la próxima vez.
  bool _useDeviceAuth = true;
  bool _emailLoading = true;
  String? _error;
  String? _storageWarning;

  /// Oculta el contador de caracteres en campos donde no aporta.
  static Widget? _noCounter(
    BuildContext context, {
    required int currentLength,
    required bool isFocused,
    required int? maxLength,
  }) => null;

  @override
  void initState() {
    super.initState();
    _loadRememberedEmail();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _loadRememberedEmail() async {
    try {
      final email = await _session.rememberedEmail();
      if (!mounted) return;
      if (email != null && _emailController.text.isEmpty) {
        _emailController.text = email;
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _storageWarning = 'No se pudo cargar el correo guardado.',
        );
      }
    } finally {
      if (mounted) setState(() => _emailLoading = false);
    }
    await _prepareDeviceAuth();
  }

  /// Si la última vez se eligió entrar con huella, la pide de una vez.
  Future<void> _prepareDeviceAuth() async {
    final available = await DeviceAuth.instance.isAvailable();
    if (!available) {
      // En la web, o si el teléfono ya no tiene huella ni PIN, una sesión
      // guardada se podría abrir sin comprobar quién es.
      await _session.clear();
      return;
    }
    final saved = await _session.hasSavedSession();
    if (!mounted) return;
    setState(() {
      _deviceAuth = true;
      _canQuickEnter = saved;
    });
    if (saved) await _enterWithDevice();
  }

  Future<void> _enterWithDevice() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final app = AppScope.read(context);
    try {
      if (!await DeviceAuth.instance.authenticate()) return;
      final user = await _session.restore();
      if (user != null) {
        app.signIn(user);
      } else if (mounted) {
        setState(() {
          _canQuickEnter = false;
          _error = 'Por seguridad, escribe tu contraseña esta vez.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Si se pidió, guarda el correo y la sesión (para no tener que volver a
  /// entrar). Devuelve un aviso si no se pudo, sin impedir la entrada.
  Future<String?> _persistLogin(AppUser user) async {
    try {
      await _session.rememberEmail(_rememberEmail ? user.email : null);
      if (_deviceAuth && _useDeviceAuth) {
        await _session.save(user.id);
      } else {
        await _session.clear();
      }
      return null;
    } catch (_) {
      return 'Iniciaste sesión, pero no se pudo recordar tu correo ni la '
          'entrada con huella. La próxima vez escribe tu contraseña.';
    }
  }

  void _toggleMode() {
    setState(() {
      _isRegister = !_isRegister;
      _error = null;
      _confirmController.clear();
    });
    _formKey.currentState?.reset();
  }

  Future<void> _submit() async {
    if (_loading || _emailLoading) return;
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);
    try {
      // Al registrarse la cuenta queda abierta: no hace falta calcular de
      // nuevo el hash de la contraseña para entrar.
      final user = _isRegister
          ? await _auth.getUser(
              await _auth.register(
                name: _nameController.text,
                email: _emailController.text,
                password: _passwordController.text,
              ),
            )
          : await _auth.login(
              email: _emailController.text,
              password: _passwordController.text,
            );
      if (!mounted) return;
      if (user == null) {
        setState(() => _error = 'Correo o contraseña incorrectos.');
        return;
      }
      await _enter(user);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Entra con Google. La primera vez crea la cuenta, o la conecta a la que
  /// ya tenía ese correo.
  Future<void> _submitGoogle() async {
    if (_loading || _emailLoading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final accounts = GoogleAccountService();
    try {
      final identity = await GoogleAuth.instance.signIn();
      if (identity == null) return;
      var user = await accounts.open(identity);
      if (user == null) {
        if (await accounts.emailHasAccount(identity.email)) {
          if (!mounted) return;
          final password = await _askPassword(identity.email);
          if (password == null) return;
          user = await _auth.login(email: identity.email, password: password);
          if (user == null) {
            if (mounted) {
              setState(() => _error = 'La contraseña no es correcta.');
            }
            return;
          }
          await accounts.link(user.id, identity);
        } else {
          user = await accounts.create(identity);
        }
      }
      if (mounted) await _enter(user);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<String?> _askPassword(String email) => showDialog<String>(
    context: context,
    builder: (dialogContext) => TextControllersScope(
      initialTexts: const [''],
      builder: (context, controllers) {
        void confirm() => Navigator.pop(dialogContext, controllers.single.text);
        return AlertDialog(
          title: const Text('Conecta tu cuenta'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Ya tienes una cuenta con $email. Escribe su contraseña esta '
                'vez; después podrás entrar con Google.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controllers.single,
                obscureText: true,
                autofocus: true,
                maxLength: InputLimits.password,
                onSubmitted: (_) => confirm(),
                decoration: const InputDecoration(
                  labelText: 'Contraseña de NuevoDia',
                  counterText: '',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(onPressed: confirm, child: const Text('Conectar')),
          ],
        );
      },
    ),
  );

  /// Recuerda lo que se pidió, saluda y abre la app.
  Future<void> _enter(AppUser user) async {
    final app = AppScope.read(context);
    final warning = await _persistLogin(user);
    if (!mounted) return;
    if (warning != null) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Sesión iniciada'),
          content: Text(warning),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );
      if (!mounted) return;
    }

    await showDialog<void>(
      context: context,
      builder: (_) => const _SunWelcomeDialog(),
    );
    app.signIn(user);
  }

  @override
  Widget build(BuildContext context) {
    final busy = _loading || _emailLoading;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFF8E1), Color(0xFFE2F2ED), Color(0xFFE4F3F4)],
          ),
        ),
        child: Stack(
          children: [
            const Positioned(
              top: 28,
              right: 12,
              child: ExcludeSemantics(
                child: Icon(
                  Icons.wb_sunny,
                  size: 150,
                  color: Color(0x33E6A700),
                ),
              ),
            ),
            const Positioned(
              bottom: 30,
              left: 18,
              child: ExcludeSemantics(
                child: Icon(
                  Icons.trending_up,
                  size: 110,
                  color: Color(0x33168B70),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Card(
                      color: const Color(0xF8FFFFFF),
                      elevation: 10,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: AutofillGroup(
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Icon(
                                  Icons.account_balance_wallet_rounded,
                                  size: 64,
                                  color: AppColors.brand,
                                ),
                                const SizedBox(height: 12),
                                Semantics(
                                  header: true,
                                  child: const Text(
                                    'NuevoDia',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.brand,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _isRegister
                                      ? 'Crea tu cuenta y organiza tu dinero'
                                      : 'Administra mejor tu dinero',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.grey.shade700,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 24),
                                if (_isRegister) ...[
                                  const DataLocationNotice(),
                                  const SizedBox(height: 16),
                                  TextFormField(
                                    controller: _nameController,
                                    enabled: !busy,
                                    textInputAction: TextInputAction.next,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    autofillHints: const [AutofillHints.name],
                                    maxLength: InputLimits.name,
                                    decoration: const InputDecoration(
                                      labelText: 'Nombre',
                                      prefixIcon: Icon(Icons.person_outline),
                                    ),
                                    validator: (v) =>
                                        AuthService.nameProblem(v ?? ''),
                                  ),
                                  const SizedBox(height: 14),
                                ],
                                TextFormField(
                                  controller: _emailController,
                                  enabled: !busy,
                                  keyboardType: TextInputType.emailAddress,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.email],
                                  maxLength: InputLimits.email,
                                  buildCounter: _noCounter,
                                  decoration: const InputDecoration(
                                    labelText: 'Correo electrónico',
                                    prefixIcon: Icon(Icons.email_outlined),
                                  ),
                                  validator: (v) => AuthService.emailProblem(
                                    (v ?? '').trim().toLowerCase(),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                TextFormField(
                                  controller: _passwordController,
                                  enabled: !busy,
                                  obscureText: _obscurePassword,
                                  maxLength: InputLimits.password,
                                  buildCounter: _noCounter,
                                  textInputAction: _isRegister
                                      ? TextInputAction.next
                                      : TextInputAction.done,
                                  onFieldSubmitted: _isRegister
                                      ? null
                                      : (_) => _submit(),
                                  autofillHints: [
                                    _isRegister
                                        ? AutofillHints.newPassword
                                        : AutofillHints.password,
                                  ],
                                  decoration: InputDecoration(
                                    labelText: 'Contraseña',
                                    prefixIcon: const Icon(Icons.lock_outline),
                                    helperText: _isRegister
                                        ? 'Mínimo 8 caracteres, con letras y '
                                              'números.'
                                        : null,
                                    suffixIcon: IconButton(
                                      tooltip: _obscurePassword
                                          ? 'Mostrar contraseña'
                                          : 'Ocultar contraseña',
                                      onPressed: () => setState(
                                        () => _obscurePassword =
                                            !_obscurePassword,
                                      ),
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility
                                            : Icons.visibility_off,
                                      ),
                                    ),
                                  ),
                                  validator: (v) {
                                    if ((v ?? '').isEmpty) {
                                      return 'Escribe tu contraseña.';
                                    }
                                    return _isRegister
                                        ? AuthService.passwordProblem(v!)
                                        : null;
                                  },
                                ),
                                if (_isRegister) ...[
                                  const SizedBox(height: 14),
                                  TextFormField(
                                    controller: _confirmController,
                                    enabled: !busy,
                                    obscureText: _obscurePassword,
                                    textInputAction: TextInputAction.done,
                                    onFieldSubmitted: (_) => _submit(),
                                    decoration: const InputDecoration(
                                      labelText: 'Repite la contraseña',
                                      prefixIcon: Icon(Icons.lock_outline),
                                    ),
                                    validator: (v) =>
                                        v != _passwordController.text
                                        ? 'Las contraseñas no coinciden.'
                                        : null,
                                  ),
                                ],
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  value: _rememberEmail,
                                  onChanged: busy
                                      ? null
                                      : (value) => setState(
                                          () => _rememberEmail = value ?? false,
                                        ),
                                  title: const Text('Recordar mi correo'),
                                  dense: true,
                                ),
                                if (_deviceAuth)
                                  CheckboxListTile(
                                    contentPadding: EdgeInsets.zero,
                                    controlAffinity:
                                        ListTileControlAffinity.leading,
                                    value: _useDeviceAuth,
                                    onChanged: busy
                                        ? null
                                        : (value) => setState(
                                            () =>
                                                _useDeviceAuth = value ?? false,
                                          ),
                                    title: const Text(
                                      'Entrar con huella o PIN la próxima vez',
                                    ),
                                    subtitle: const Text(
                                      'Usa la seguridad de tu celular. Quien '
                                      'pueda desbloquearlo podrá entrar.',
                                    ),
                                    dense: true,
                                  ),
                                if (_storageWarning != null)
                                  Text(
                                    _storageWarning!,
                                    style: TextStyle(
                                      color: scheme.error,
                                      fontSize: 12,
                                    ),
                                  ),
                                if (_error != null) ...[
                                  const SizedBox(height: 4),
                                  Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      _error!,
                                      style: TextStyle(color: scheme.error),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 16),
                                SizedBox(
                                  height: 50,
                                  child: FilledButton(
                                    onPressed: busy ? null : _submit,
                                    child: busy
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : Text(
                                            _isRegister
                                                ? 'Crear cuenta'
                                                : 'Iniciar sesión',
                                          ),
                                  ),
                                ),
                                if (GoogleAuth.instance.isAvailable) ...[
                                  const SizedBox(height: 10),
                                  GoogleButton(
                                    onPressed: busy ? null : _submitGoogle,
                                  ),
                                ],
                                if (_canQuickEnter && !_isRegister) ...[
                                  const SizedBox(height: 10),
                                  OutlinedButton.icon(
                                    onPressed: busy ? null : _enterWithDevice,
                                    icon: const Icon(Icons.fingerprint),
                                    label: const Text(
                                      'Entrar con huella o PIN',
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                TextButton(
                                  onPressed: busy ? null : _toggleMode,
                                  child: Text(
                                    _isRegister
                                        ? 'Ya tengo una cuenta'
                                        : '¿No tienes cuenta? Regístrate',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SunWelcomeDialog extends StatefulWidget {
  const _SunWelcomeDialog();

  @override
  State<_SunWelcomeDialog> createState() => _SunWelcomeDialogState();
}

class _SunWelcomeDialogState extends State<_SunWelcomeDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _scale = CurvedAnimation(parent: _controller, curve: Curves.elasticOut);
    _controller.forward();

    Future<void>.delayed(const Duration(milliseconds: 1200), _close);
  }

  void _close() {
    if (_closed || !mounted) return;
    _closed = true;
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _close,
      child: Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _controller,
                builder: (context, child) => Transform.rotate(
                  angle: -0.12 + (_controller.value * 0.24),
                  child: ScaleTransition(scale: _scale, child: child),
                ),
                // Icono y no emoji: el emoji obliga a descargar una fuente de
                // Google, que la política de seguridad del sitio bloquea.
                child: const Icon(
                  Icons.wb_sunny_rounded,
                  size: 96,
                  color: Color(0xFFF4B400),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '¡Te damos la bienvenida!',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text('Tu día financiero comienza ahora.'),
            ],
          ),
        ),
      ),
    );
  }
}
