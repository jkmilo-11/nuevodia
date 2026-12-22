import 'balance.dart';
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
    required this.activeIncome,
    required this.passiveIncome,
    required this.totalExpenses,
    required this.netSavings,
    required this.categoryTotals,
    required this.goalCount,
    required this.completedGoals,
    required this.totalSaved,
    required this.totalGoalAmount,
    required this.balance,
  });

  final DateTime month;
  final double activeIncome;
  final double passiveIncome;
  final double totalExpenses;

  /// Dinero apartado en metas durante el mes (aportes menos retiros).
  final double netSavings;

  /// Gastos por categoría, de mayor a menor.
  final List<CategoryTotal> categoryTotals;
  final int goalCount;
  final int completedGoals;
  final double totalSaved;
  final double totalGoalAmount;

  /// Saldo acumulado al terminar el mes (o hasta hoy, en el mes en curso).
  final Balance balance;

  double get totalIncome => activeIncome + passiveIncome;

  /// Lo que sobró de los ingresos del mes, después de los gastos y del
  /// dinero apartado en metas. No incluye lo que venía de meses anteriores.
  double get monthResult => totalIncome - totalExpenses - netSavings;

  double get needsExpenses => _groupTotal(BudgetGroup.needs);
  double get wantsExpenses => _groupTotal(BudgetGroup.wants);

  double get needsLimit => totalIncome * 0.50;
  double get wantsLimit => totalIncome * 0.30;
  double get savingsTarget => totalIncome * 0.20;

  /// Ahorro que todavía cabe este mes sin pasar de lo que sobra.
  double get suggestedSavings {
    final pending = savingsTarget - netSavings;
    if (pending <= 0 || monthResult <= 0) return 0;
    return pending < monthResult ? pending : monthResult;
  }

  double get savingsProgress => totalGoalAmount > 0
      ? (totalSaved / totalGoalAmount).clamp(0.0, 1.0)
      : 0.0;

  double _groupTotal(BudgetGroup group) => categoryTotals
      .where((c) => c.group == group)
      .fold(0.0, (sum, c) => sum + c.total);
}
