import '../models/expense.dart';
import '../models/income.dart';
import '../models/monthly_summary.dart';
import '../models/savings_goal.dart';
import 'balance_service.dart';
import 'expense_service.dart';
import 'income_service.dart';
import 'savings_goal_service.dart';

/// Lo que entró y salió en un periodo.
class PeriodTotals {
  const PeriodTotals({
    required this.income,
    required this.spent,
    required this.saved,
  });

  final double income;
  final double spent;

  /// Aportes a metas menos retiros.
  final double saved;

  /// Lo que quedó después de gastar y apartar.
  double get left => income - spent - saved;
}

/// Cómo va el dinero día a día en un mes.
class DailyAnalysis {
  const DailyAnalysis({
    required this.today,
    required this.week,
    required this.month,
    required this.isCurrentMonth,
    required this.elapsedDays,
    required this.previousSpent,
    required this.spentByDay,
    required this.dailyAllowance,
    required this.spentToday,
  });

  final PeriodTotals today;

  /// Desde el lunes. Puede incluir días del mes anterior.
  final PeriodTotals week;
  final PeriodTotals month;
  final bool isCurrentMonth;

  /// Días transcurridos: hasta hoy en el mes en curso, o el mes completo.
  final int elapsedDays;

  /// Gasto del mes anterior en esos mismos días, o `null` si no hubo.
  final double? previousSpent;

  /// Gasto de cada día; el índice 0 es el día 1.
  final List<double> spentByDay;

  /// Lo que se podía gastar hoy, antes de los gastos de hoy, para que el
  /// saldo alcance hasta fin de mes. Cero si el saldo ya es negativo.
  final double dailyAllowance;
  final double spentToday;

  double get averagePerDay => month.spent / elapsedDays;

  /// Lo que todavía se puede gastar hoy; negativo si ya se pasó.
  double get leftToday => dailyAllowance - spentToday;
}

/// Cierre de un mes.
class MonthlyReport {
  const MonthlyReport({
    required this.month,
    required this.isPartial,
    required this.activeIncome,
    required this.passiveIncome,
    required this.spent,
    required this.saved,
    required this.topCategories,
    required this.openingBalance,
    required this.closingBalance,
    required this.previousIncome,
    required this.previousSpent,
    required this.biggestExpense,
    required this.movementCount,
  });

  final DateTime month;

  /// El mes todavía no termina.
  final bool isPartial;
  final double activeIncome;
  final double passiveIncome;
  final double spent;

  /// Aportes a metas menos retiros.
  final double saved;
  final List<CategoryTotal> topCategories;
  final double openingBalance;
  final double closingBalance;

  /// Del mes anterior; `null` si no tuvo movimientos.
  final double? previousIncome;
  final double? previousSpent;
  final Expense? biggestExpense;
  final int movementCount;

  double get income => activeIncome + passiveIncome;

  /// Lo que no se gastó ni se apartó.
  double get left => income - spent - saved;
}

class AnalysisService {
  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static double _incomeIn(List<Income> items, DateTime from, DateTime to) =>
      items
          .where((i) => !i.date.isBefore(from) && i.date.isBefore(to))
          .fold(0.0, (sum, i) => sum + i.amount);

  static double _spentIn(List<Expense> items, DateTime from, DateTime to) =>
      items
          .where((e) => !e.date.isBefore(from) && e.date.isBefore(to))
          .fold(0.0, (sum, e) => sum + e.amount);

  static double _savedIn(
    List<SavingsContribution> items,
    DateTime from,
    DateTime to,
  ) => items
      .where((c) => !c.date.isBefore(from) && c.date.isBefore(to))
      .fold(0.0, (sum, c) => sum + c.amount);

  static int _daysIn(DateTime month) =>
      DateTime(month.year, month.month + 1, 0).day;

  Future<DailyAnalysis> getAnalysis(
    int userId,
    DateTime month, {
    DateTime? now,
  }) async {
    final today = _day(now ?? DateTime.now());
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final monday = DateTime(
      today.year,
      today.month,
      today.day - (today.weekday - 1),
    );
    final start = DateTime(month.year, month.month);
    final end = DateTime(month.year, month.month + 1);
    final days = _daysIn(start);
    final isCurrent = today.year == start.year && today.month == start.month;
    final elapsed = isCurrent ? today.day : days;

    final incomes = await IncomeService().getIncomes(userId);
    final expenses = await ExpenseService().getAllExpenses(userId);
    final savings = await SavingsGoalService().getAllContributions(userId);
    PeriodTotals totals(DateTime from, DateTime to) => PeriodTotals(
      income: _incomeIn(incomes, from, to),
      spent: _spentIn(expenses, from, to),
      saved: _savedIn(savings, from, to),
    );

    // Mismo número de días del mes anterior. Si este mes tiene más días que
    // el anterior, se compara con el anterior completo.
    final previousStart = DateTime(start.year, start.month - 1);
    final previousDays = _daysIn(previousStart);
    final compared = !isCurrent || elapsed > previousDays
        ? previousDays
        : elapsed;
    final previousMonthSpent = _spentIn(expenses, previousStart, start);

    final byDay = List<double>.filled(days, 0);
    for (final e in expenses) {
      if (!e.date.isBefore(start) && e.date.isBefore(end)) {
        byDay[e.date.day - 1] += e.amount;
      }
    }

    final todayTotals = totals(today, tomorrow);
    var allowance = 0.0;
    if (isCurrent) {
      final balance = await BalanceService().getBalance(userId);
      final beforeSpending = balance.available + todayTotals.spent;
      if (beforeSpending > 0) {
        allowance = beforeSpending / (days - today.day + 1);
      }
    }

    return DailyAnalysis(
      today: todayTotals,
      week: totals(monday, tomorrow),
      month: totals(start, end),
      isCurrentMonth: isCurrent,
      elapsedDays: elapsed,
      previousSpent: previousMonthSpent == 0
          ? null
          : _spentIn(
              expenses,
              previousStart,
              DateTime(previousStart.year, previousStart.month, compared + 1),
            ),
      spentByDay: byDay,
      dailyAllowance: allowance,
      spentToday: todayTotals.spent,
    );
  }

  Future<MonthlyReport> getReport(
    int userId,
    DateTime month, {
    DateTime? now,
  }) async {
    final today = now ?? DateTime.now();
    final start = DateTime(month.year, month.month);
    final end = DateTime(month.year, month.month + 1);
    final previous = DateTime(month.year, month.month - 1);
    bool inMonth(DateTime d) => !d.isBefore(start) && d.isBefore(end);
    bool inPrevious(DateTime d) => !d.isBefore(previous) && d.isBefore(start);

    final allIncomes = await IncomeService().getIncomes(userId);
    final allExpenses = await ExpenseService().getAllExpenses(userId);
    final savings = await SavingsGoalService().getAllContributions(userId);
    final incomes = allIncomes.where((i) => inMonth(i.date)).toList();
    final expenses = allExpenses.where((e) => inMonth(e.date)).toList();
    final hasPrevious =
        allIncomes.any((i) => inPrevious(i.date)) ||
        allExpenses.any((e) => inPrevious(e.date)) ||
        savings.any((c) => inPrevious(c.date));

    double incomeOf(IncomeType type) => incomes
        .where((i) => i.type == type)
        .fold(0.0, (sum, i) => sum + i.amount);
    final byCategory = <String, double>{};
    Expense? biggest;
    for (final e in expenses) {
      byCategory[e.category] = (byCategory[e.category] ?? 0) + e.amount;
      if (biggest == null || e.amount > biggest.amount) biggest = e;
    }
    final categories = [
      for (final entry in byCategory.entries)
        CategoryTotal(entry.key, entry.value),
    ]..sort((a, b) => b.total.compareTo(a.total));

    final balances = BalanceService();
    return MonthlyReport(
      month: start,
      isPartial: inMonth(today),
      activeIncome: incomeOf(IncomeType.active),
      passiveIncome: incomeOf(IncomeType.passive),
      spent: expenses.fold(0.0, (sum, e) => sum + e.amount),
      saved: _savedIn(savings, start, end),
      topCategories: categories.take(3).toList(),
      openingBalance: (await balances.getBalance(
        userId,
        before: start,
      )).available,
      closingBalance: (await balances.getBalance(
        userId,
        before: end,
      )).available,
      previousIncome: hasPrevious
          ? _incomeIn(allIncomes, previous, start)
          : null,
      previousSpent: hasPrevious
          ? _spentIn(allExpenses, previous, start)
          : null,
      biggestExpense: biggest,
      movementCount:
          incomes.length +
          expenses.length +
          savings.where((c) => inMonth(c.date)).length,
    );
  }
}
