import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'screens/auth_screen.dart';
import 'screens/home_shell.dart';
import 'services/session_service.dart';
import 'state/app_state.dart';
import 'widgets/inactivity_guard.dart';
import 'theme/app_theme.dart';
import 'utils/error_handlers.dart';
import 'utils/file_saver/file_saver.dart';
import 'widgets/skeleton.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorHandlers();

  // En web se usa SQLite compilado a WebAssembly. En Android/iOS/macOS
  // sqflite usa el motor nativo por defecto, así que no se cambia.
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  }
  await initializeDateFormatting('es');

  // Copias de respaldos que quedaron al enviarlos la vez anterior.
  unawaited(deleteTemporaryFiles());

  runApp(NuevoDiaApp(state: AppState()));
}

class NuevoDiaApp extends StatelessWidget {
  const NuevoDiaApp({
    super.key,
    required this.state,
    this.restoreSession = true,
  });

  final AppState state;

  /// Si se intenta recuperar la sesión guardada al abrir la app.
  final bool restoreSession;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        title: 'NuevoDia',
        scaffoldMessengerKey: appMessengerKey,
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        locale: const Locale('es', 'CO'),
        supportedLocales: const [Locale('es', 'CO'), Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: StartupGate(restoreSession: restoreSession),
      ),
    );
  }
}

/// Recupera la sesión guardada y muestra el inicio de sesión o la app.
class StartupGate extends StatefulWidget {
  const StartupGate({super.key, this.restoreSession = true});

  final bool restoreSession;

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  late bool _restoring = widget.restoreSession;

  @override
  void initState() {
    super.initState();
    if (_restoring) _restore();
  }

  Future<void> _restore() async {
    try {
      final user = await SessionService().restore();
      if (user != null && mounted) {
        AppScope.read(context).signIn(user, keepSession: true);
      }
    } catch (_) {
      // Si no se puede recuperar la sesión, se pide entrar de nuevo.
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_restoring) {
      return Scaffold(
        appBar: AppBar(title: const Text('NuevoDia')),
        body: Skeleton.dashboard(),
      );
    }
    final signedIn = AppScope.of(context).user != null;
    return signedIn
        ? const InactivityGuard(child: HomeShell())
        : const AuthScreen();
  }
}
