import '../models/income.dart';
import '../models/monthly_summary.dart';
import '../utils/dates.dart';
import '../utils/money.dart';
import 'balance_service.dart';
import 'expense_service.dart';
import 'income_service.dart';
import 'savings_goal_service.dart';

/// Calcula el resumen financiero de un mes: ingresos, gastos, ahorro,
/// presupuesto 50/30/20 y recomendaciones.
class SummaryService {
  Future<MonthlySummary> getMonthlySummary(int userId, DateTime month) async {
    // Los montos están cifrados, así que las sumas se hacen aquí y no en
    // SQL. Las consultas solo filtran por usuario y fecha.
    final incomes = await IncomeService().getIncomes(userId, month: month);
    final expenses = await ExpenseService().getExpenses(userId, month);
    final goalService = SavingsGoalService();
    final netSavings = await goalService.getMonthlyNetSavings(userId, month);
    final goals = await goalService.getGoals(userId);

    final byCategory = <String, double>{};
    for (final expense in expenses) {
      byCategory.update(
        expense.category,
        (total) => total + expense.amount,
        ifAbsent: () => expense.amount,
      );
    }
    final categoryTotals = [
      for (final entry in byCategory.entries)
        CategoryTotal(entry.key, entry.value),
    ]..sort((a, b) => b.total.compareTo(a.total));

    double sum<T>(Iterable<T> items, double Function(T) value) =>
        items.fold(0.0, (total, item) => total + value(item));

    return MonthlySummary(
      month: startOfMonth(month),
      activeIncome: sum(
        incomes.where((i) => i.type == IncomeType.active),
        (i) => i.amount,
      ),
      passiveIncome: sum(
        incomes.where((i) => i.type == IncomeType.passive),
        (i) => i.amount,
      ),
      totalExpenses: sum(categoryTotals, (c) => c.total),
      netSavings: netSavings,
      categoryTotals: categoryTotals,
      goalCount: goals.length,
      completedGoals: goals.where((g) => g.isCompleted).length,
      totalSaved: sum(goals, (g) => g.savedAmount),
      totalGoalAmount: sum(goals, (g) => g.targetAmount),
      balance: await BalanceService().getBalance(
        userId,
        before: DateTime(month.year, month.month + 1),
      ),
    );
  }

  /// Recomendaciones concretas a partir de los números del mes.
  List<String> recommendations(MonthlySummary summary) {
    final income = summary.totalIncome;
    final label = monthLabel(summary.month).toLowerCase();

    if (income <= 0) {
      return [
        'Registra tus ingresos de $label para calcular tu presupuesto y '
            'recibir recomendaciones.',
      ];
    }

    final tips = <String>[];
    final expenseShare = summary.totalExpenses / income * 100;

    if (summary.totalExpenses > income) {
      tips.add(
        'Tus gastos superan tus ingresos del mes por '
        '${formatMoney(summary.totalExpenses - income)}. Revisa los gastos que '
        'puedes aplazar y prioriza los necesarios.',
      );
    } else if (expenseShare >= 80) {
      tips.add(
        'Tus gastos ya son el ${expenseShare.toStringAsFixed(0)} % de tus '
        'ingresos. Revisa si puedes reducir algunos gastos no esenciales.',
      );
    } else {
      tips.add(
        'Tus gastos son el ${expenseShare.toStringAsFixed(0)} % de tus '
        'ingresos. Vas bien; sigue registrando tus movimientos.',
      );
    }

    if (summary.categoryTotals.isNotEmpty && summary.totalExpenses > 0) {
      final top = summary.categoryTotals.first;
      final share = top.total / summary.totalExpenses * 100;
      tips.add(
        '${top.category} es tu mayor gasto: ${formatMoney(top.total)} '
        '(${share.toStringAsFixed(0)} % de lo que gastaste).',
      );
    }

    if (summary.wantsExpenses > summary.wantsLimit) {
      tips.add(
        'Tus deseos (entretenimiento y otros) pasan del 30 % '
        'recomendado por ${formatMoney(summary.wantsExpenses - summary.wantsLimit)}.',
      );
    }

    final left = summary.monthResult;
    if (left > 0) {
      tips.add(
        'Este mes te sobran ${formatMoney(left)}. '
        '${summary.suggestedSavings > 0 ? 'Podrías apartar ${formatMoney(summary.suggestedSavings)} para llegar al 20 % de ahorro.' : 'Ya apartaste el 20 % recomendado para ahorro.'}',
      );
    } else if (left < 0) {
      tips.add(
        'Este mes salió más dinero del que entró (${formatMoney(left)}). Evita '
        'asumir nuevos compromisos hasta revisar tu presupuesto.',
      );
    }

    if (summary.goalCount == 0) {
      tips.add(
        'Todavía no tienes metas de ahorro. Crear una meta concreta, con '
        'monto y fecha, ayuda a ahorrar con constancia.',
      );
    }

    return tips;
  }
}
