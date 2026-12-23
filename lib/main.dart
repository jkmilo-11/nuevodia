import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'screens/auth_screen.dart';
import 'screens/home_shell.dart';
import 'screens/lock_screen.dart';
import 'state/app_state.dart';
import 'widgets/session_guard.dart';
import 'theme/app_theme.dart';
import 'utils/error_handlers.dart';
import 'utils/file_saver/file_saver.dart';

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
  const NuevoDiaApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: SessionGuard(
        child: MaterialApp(
          title: 'NuevoDia',
          scaffoldMessengerKey: appMessengerKey,
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          locale: const Locale('es', 'CO'),
          supportedLocales: const [Locale('es', 'CO'), Locale('es')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => LockOverlay(child: child!),
          home: const StartupGate(),
        ),
      ),
    );
  }
}

/// Muestra el inicio de sesión o la app.
class StartupGate extends StatelessWidget {
  const StartupGate({super.key});

  @override
  Widget build(BuildContext context) {
    final signedIn = AppScope.of(context).user != null;
    return signedIn ? const HomeShell() : const AuthScreen();
  }
}
