import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nuevodia/models/user.dart';
import 'package:nuevodia/state/app_state.dart';
import 'package:nuevodia/widgets/inactivity_guard.dart';

void main() {
  const user = AppUser(id: 1, name: 'Ana', email: 'ana@correo.com');

  Future<void> pumpGuard(
    WidgetTester tester,
    AppState state,
    DateTime Function() clock,
  ) => tester.pumpWidget(
    AppScope(
      state: state,
      child: MaterialApp(
        home: InactivityGuard(
          clock: clock,
          child: const Scaffold(body: Text('Inicio')),
        ),
      ),
    ),
  );

  testWidgets('cierra la sesión tras 15 minutos sin uso', (tester) async {
    var now = DateTime(2026, 12, 16, 9);
    final state = AppState()..signIn(user);
    await pumpGuard(tester, state, () => now);

    now = now.add(const Duration(minutes: 10));
    await tester.tap(find.text('Inicio'));
    await tester.pump(const Duration(seconds: 31));
    expect(state.user, isNotNull);

    now = now.add(const Duration(minutes: 15));
    await tester.pump(const Duration(seconds: 31));
    expect(state.user, isNull);
  });

  testWidgets('respeta "mantener la sesión iniciada"', (tester) async {
    var now = DateTime(2026, 12, 16, 9);
    final state = AppState()..signIn(user, keepSession: true);
    await pumpGuard(tester, state, () => now);

    now = now.add(const Duration(hours: 2));
    await tester.pump(const Duration(seconds: 31));
    expect(state.user, isNotNull);
  });
}
