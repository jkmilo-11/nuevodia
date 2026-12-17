import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nuevodia/models/savings_goal.dart';
import 'package:nuevodia/models/user.dart';
import 'package:nuevodia/screens/goals_tab.dart';
import 'package:nuevodia/state/app_state.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  group('AppState.checkMonthChange', () {
    const user = AppUser(id: 1, name: 'Ana', email: 'ana@correo.com');

    test('pasa al mes nuevo si se estaba viendo el mes en curso', () {
      var now = DateTime(2026, 12, 31, 23, 50);
      final state = AppState(clock: () => now)..signIn(user);
      expect(state.month, DateTime(2026, 12));

      expect(state.checkMonthChange(), isFalse);
      now = DateTime(2027, 1, 1, 8);
      expect(state.checkMonthChange(), isTrue);
      expect(state.month, DateTime(2027, 1));
      expect(state.isViewingCurrentMonth, isTrue);
    });

    test('respeta un mes pasado que se estaba revisando', () {
      var now = DateTime(2026, 12, 20);
      final state = AppState(clock: () => now)
        ..signIn(user)
        ..setMonth(DateTime(2026, 10));

      now = DateTime(2027, 1, 2);
      expect(state.checkMonthChange(), isTrue);
      expect(state.month, DateTime(2026, 10));
    });
  });

  testWidgets('la meta dice "Falta 1 día" en singular', (tester) async {
    final today = DateUtils.dateOnly(DateTime.now());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GoalCard(
            opensDetail: false,
            goal: SavingsGoal(
              id: 1,
              title: 'Viaje',
              targetAmount: 1000,
              savedAmount: 100,
              targetDate: today.add(const Duration(days: 1)),
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('Falta 1 día'), findsOneWidget);
    expect(find.textContaining('días'), findsNothing);
  });
}
