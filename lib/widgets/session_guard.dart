import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../utils/external_activity.dart';

/// Bloquea la app tras [timeout] sin tocarla y, en el teléfono, apenas se
/// sale de ella. Va por encima de `MaterialApp` para enterarse primero del
/// botón atrás: con la app bloqueada no debe mover lo que hay debajo.
class SessionGuard extends StatefulWidget {
  const SessionGuard({
    super.key,
    required this.child,
    this.timeout = defaultTimeout,
    this.lockOnLeave,
    this.clock = DateTime.now,
  });

  static const Duration defaultTimeout = Duration(minutes: 5);

  final Widget child;
  final Duration timeout;

  /// Bloquear al salir. Si no se indica, solo en el teléfono: en la web y en
  /// el computador se cambia de ventana a cada rato.
  final bool? lockOnLeave;

  /// Reloj inyectable para las pruebas.
  final DateTime Function() clock;

  @override
  State<SessionGuard> createState() => _SessionGuardState();
}

class _SessionGuardState extends State<SessionGuard>
    with WidgetsBindingObserver {
  static bool get _isPhone =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  late DateTime _lastActivity;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _lastActivity = widget.clock();
    WidgetsBinding.instance.addObserver(this);
    // Revisar cada poco tiempo es más barato que reiniciar un temporizador
    // con cada toque.
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        if ((widget.lockOnLeave ?? _isPhone) && !ExternalActivity.isRunning) {
          AppScope.read(context).lock();
        }
      case AppLifecycleState.resumed:
        // En segundo plano, los temporizadores pudieron no correr.
        _check();
      case AppLifecycleState.inactive || AppLifecycleState.detached:
        break;
    }
  }

  @override
  Future<bool> didPopRoute() async {
    if (!AppScope.read(context).locked) return false;
    await SystemNavigator.pop();
    return true;
  }

  void _touch([Object? _]) {
    // Un toque después del límite (con el temporizador atrasado) no revive
    // la sesión.
    _check();
    _lastActivity = widget.clock();
  }

  void _check() {
    if (!mounted) return;
    final app = AppScope.read(context);
    if (app.user == null || app.locked) {
      // Los cinco minutos empiezan al entrar: con la huella se entra sin
      // tocar la pantalla.
      _lastActivity = widget.clock();
      return;
    }
    if (widget.clock().difference(_lastActivity) >= widget.timeout) {
      app.lock();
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
