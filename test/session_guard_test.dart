import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nuevodia/models/user.dart';
import 'package:nuevodia/state/app_state.dart';
import 'package:nuevodia/utils/external_activity.dart';
import 'package:nuevodia/widgets/session_guard.dart';

void main() {
  const user = AppUser(id: 1, name: 'Ana', email: 'ana@correo.com');
  const tick = Duration(seconds: 11);

  late DateTime now;
  late AppState app;
  setUp(() {
    now = DateTime(2026, 12, 16, 9);
    app = AppState()..signIn(user);
  });

  Future<void> pumpGuard(WidgetTester tester, {bool lockOnLeave = true}) =>
      tester.pumpWidget(
        AppScope(
          state: app,
          child: SessionGuard(
            clock: () => now,
            lockOnLeave: lockOnLeave,
            child: const MaterialApp(home: Scaffold(body: Text('Inicio'))),
          ),
        ),
      );

  void leave(WidgetTester tester) {
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
  }

  testWidgets('se bloquea a los 5 minutos sin tocarla', (tester) async {
    await pumpGuard(tester);

    now = now.add(const Duration(minutes: 4));
    await tester.tap(find.text('Inicio'));
    now = now.add(const Duration(minutes: 4));
    await tester.pump(tick);
    expect(app.locked, isFalse);

    now = now.add(const Duration(minutes: 1));
    await tester.pump(tick);
    expect(app.locked, isTrue);
    expect(app.user, isNotNull);
  });

  testWidgets('desbloquear sin tocar la pantalla da otros 5 minutos', (
    tester,
  ) async {
    await pumpGuard(tester);
    now = now.add(const Duration(minutes: 6));
    await tester.pump(tick);
    expect(app.locked, isTrue);

    now = now.add(const Duration(minutes: 10));
    await tester.pump(tick);
    app.unlock();
    await tester.pump(tick);
    expect(app.locked, isFalse);
  });

  testWidgets('se bloquea al salir de la app', (tester) async {
    await pumpGuard(tester);
    leave(tester);
    expect(app.locked, isTrue);
  });

  testWidgets('no se bloquea al salir para compartir un archivo', (
    tester,
  ) async {
    await pumpGuard(tester);
    await ExternalActivity.run(() async => leave(tester));
    expect(app.locked, isFalse);
  });

  testWidgets('en la web cambiar de pestaña no bloquea', (tester) async {
    await pumpGuard(tester, lockOnLeave: false);
    leave(tester);
    expect(app.locked, isFalse);
  });
}
