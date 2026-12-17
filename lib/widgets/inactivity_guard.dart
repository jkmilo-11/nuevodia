import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';

/// Cierra la sesión tras [timeout] sin tocar la app, salvo que el usuario
/// haya pedido mantenerla. Así, en un computador compartido, la siguiente
/// persona no encuentra la cuenta abierta.
class InactivityGuard extends StatefulWidget {
  const InactivityGuard({
    super.key,
    required this.child,
    this.timeout = defaultTimeout,
    this.clock = DateTime.now,
  });

  static const Duration defaultTimeout = Duration(minutes: 15);

  final Widget child;
  final Duration timeout;

  /// Reloj inyectable para las pruebas.
  final DateTime Function() clock;

  @override
  State<InactivityGuard> createState() => _InactivityGuardState();
}

class _InactivityGuardState extends State<InactivityGuard>
    with WidgetsBindingObserver {
  late DateTime _lastActivity = widget.clock();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Revisar cada poco tiempo es más barato que reiniciar un temporizador
    // con cada toque.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Al volver de segundo plano, los temporizadores pudieron no correr.
    if (state == AppLifecycleState.resumed) _check();
  }

  void _touch([Object? _]) => _lastActivity = widget.clock();

  void _check() {
    if (!mounted) return;
    final app = AppScope.read(context);
    if (app.user == null || app.keepSession) return;
    if (widget.clock().difference(_lastActivity) >= widget.timeout) {
      app.signOut();
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Cerramos tu sesión por inactividad.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _touch,
      onPointerMove: _touch,
      onPointerSignal: _touch,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (_, _) {
          _touch();
          return KeyEventResult.ignored;
        },
        child: widget.child,
      ),
    );
  }
}
