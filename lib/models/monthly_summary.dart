import 'category.dart';

class CategoryTotal {
  const CategoryTotal(this.category, this.total);

  final String category;
  final double total;

  BudgetGroup get group => ExpenseCategory.byName(category).group;
}

/// Todo lo que el inicio y el análisis necesitan de un mes.
class MonthlySummary {
  const MonthlySummary({
    required this.month,
    required this.grossIncome,
    required this.deductions,
    required this.netIncome,
    required this.totalExpenses,
    required this.netSavings,
    required this.categoryTotals,
    required this.goalCount,
    required this.completedGoals,
    required this.totalSaved,
    required this.totalGoalAmount,
  });

  final DateTime month;
  final double grossIncome;
  final double deductions;
  final double netIncome;
  final double totalExpenses;

  /// Dinero apartado en metas durante el mes (aportes menos retiros).
  final double netSavings;

  /// Gastos por categoría, de mayor a menor.
  final List<CategoryTotal> categoryTotals;
  final int goalCount;
  final int completedGoals;
  final double totalSaved;
  final double totalGoalAmount;

  /// Lo que queda después de gastos y del dinero apartado en metas.
  double get availableMoney => netIncome - totalExpenses - netSavings;

  double get needsExpenses => _groupTotal(BudgetGroup.needs);
  double get wantsExpenses => _groupTotal(BudgetGroup.wants);

  double get needsLimit => netIncome * 0.50;
  double get wantsLimit => netIncome * 0.30;
  double get savingsTarget => netIncome * 0.20;

  /// Ahorro que todavía cabe este mes sin pasar del dinero disponible.
  double get suggestedSavings {
    final pending = savingsTarget - netSavings;
    if (pending <= 0 || availableMoney <= 0) return 0;
    return pending < availableMoney ? pending : availableMoney;
  }

  double get savingsProgress => totalGoalAmount > 0
      ? (totalSaved / totalGoalAmount).clamp(0.0, 1.0)
      : 0.0;

  double _groupTotal(BudgetGroup group) => categoryTotals
      .where((c) => c.group == group)
      .fold(0.0, (sum, c) => sum + c.total);
}
