import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:nuevodia/database/database_helper.dart';
import 'package:nuevodia/models/income.dart';
import 'package:nuevodia/services/analysis_service.dart';
import 'package:nuevodia/services/auth_service.dart';
import 'package:nuevodia/services/balance_service.dart';
import 'package:nuevodia/services/expense_service.dart';
import 'package:nuevodia/services/income_service.dart';
import 'package:nuevodia/services/report_pdf.dart';
import 'package:nuevodia/services/savings_goal_service.dart';

import 'helpers/test_database.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));
  setUp(() {
    AuthService.pbkdf2Iterations = 1000;
    return useInMemoryDatabase();
  });
  tearDown(DatabaseHelper.reset);

  late int userId;
  Future<void> spend(DateTime date, double amount, [String? category]) =>
      ExpenseService().saveExpense(
        userId: userId,
        category: category ?? 'Alimentación',
        description: 'Gasto',
        amount: amount,
        date: date,
      );
  Future<void> earn(DateTime date, double amount, IncomeType type) =>
      IncomeService().saveIncome(
        userId: userId,
        date: date,
        amount: amount,
        type: type,
        description: 'Ingreso',
      );

  setUp(() async {
    userId = await AuthService().register(
      name: 'Ana',
      email: 'ana@correo.com',
      password: 'secreta123',
    );
    await BalanceService().setOpeningBalance(userId, 1000);
    await earn(DateTime(2026, 11, 5), 5000, IncomeType.active);
    await spend(DateTime(2026, 11, 10), 2000);
    await spend(DateTime(2026, 11, 30), 1000);
    await earn(DateTime(2026, 12, 1), 6000, IncomeType.active);
    await earn(DateTime(2026, 12, 2), 2000, IncomeType.passive);
    await spend(DateTime(2026, 12, 20), 700, 'Transporte');
    await spend(DateTime(2026, 12, 21), 300);
    await spend(DateTime(2026, 12, 22), 500);
  });

  test('separa hoy, la semana desde el lunes y el mes', () async {
    // Martes 22 de diciembre de 2026.
    final a = await AnalysisService().getAnalysis(
      userId,
      DateTime(2026, 12),
      now: DateTime(2026, 12, 22, 18),
    );
    expect(a.today.spent, 500);
    expect(a.week.spent, 800);
    expect(a.month.spent, 1500);
    expect(a.month.income, 8000);
    expect(a.month.left, 6500);
    expect(a.averagePerDay, closeTo(1500 / 22, 0.001));
    expect(a.spentByDay, hasLength(31));
    expect(a.spentByDay[19], 700);
    // Hasta el 22 de noviembre: no cuenta el gasto del 30.
    expect(a.previousSpent, 2000);
    // Saldo antes de gastar hoy: 10.000, para 10 días.
    expect(a.dailyAllowance, 1000);
    expect(a.leftToday, 500);
  });

  test('lo apartado en metas no cuenta como lo que quedó', () async {
    final goals = SavingsGoalService();
    final goalId = await goals.createGoal(
      userId: userId,
      title: 'Viaje',
      targetAmount: 5000,
      targetDate: DateTime(2090),
    );
    await goals.addSavings(userId: userId, goalId: goalId, amount: 400);
    final now = DateTime.now();
    final service = AnalysisService();
    final a = await service.getAnalysis(userId, now, now: now);
    expect(a.today.saved, 400);
    expect(a.today.left, a.today.income - a.today.spent - 400);
    // Un mes con solo ahorros también tiene informe.
    expect((await service.getReport(userId, now)).movementCount, isPositive);
  });

  test('un mes pasado se compara completo y no da cupo diario', () async {
    final a = await AnalysisService().getAnalysis(
      userId,
      DateTime(2026, 11),
      now: DateTime(2026, 12, 22),
    );
    expect(a.isCurrentMonth, isFalse);
    expect(a.elapsedDays, 30);
    expect(a.month.spent, 3000);
    expect(a.previousSpent, isNull);
    expect(a.dailyAllowance, 0);
  });

  test('el informe cuadra con los saldos y se convierte en PDF', () async {
    final r = await AnalysisService().getReport(
      userId,
      DateTime(2026, 12),
      now: DateTime(2027, 1, 2),
    );
    expect(r.isPartial, isFalse);
    expect(r.activeIncome, 6000);
    expect(r.passiveIncome, 2000);
    expect(r.spent, 1500);
    expect(r.left, 6500);
    expect(r.openingBalance, 3000);
    expect(r.closingBalance, r.openingBalance + r.left);
    expect(r.topCategories.first.total, 800);
    expect(r.biggestExpense?.amount, 700);
    expect(r.previousIncome, 5000);
    expect(r.previousSpent, 3000);

    final pdf = await buildReportPdf(r, 'Ana Ñañez 😀');
    expect(latin1.decode(pdf.sublist(0, 5)), '%PDF-');
  });
}
