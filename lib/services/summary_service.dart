import '../database/database_helper.dart';
import '../models/monthly_summary.dart';
import '../utils/dates.dart';
import '../utils/money.dart';

/// Calcula el resumen financiero de un mes: ingresos, gastos, ahorro,
/// presupuesto 50/30/20 y recomendaciones.
class SummaryService {
  final DatabaseHelper _helper = DatabaseHelper.instance;

  Future<MonthlySummary> getMonthlySummary(int userId, DateTime month) async {
    final db = await _helper.database;
    final range = monthDateRange(month);

    final income = (await db.rawQuery(
      'SELECT SUM(gross_income) AS gross, SUM(deductions) AS deductions, '
      'SUM(net_income) AS net FROM monthly_income '
      'WHERE user_id = ? AND month = ?',
      [userId, monthKey(month)],
    )).first;

    final categories = await db.rawQuery(
      'SELECT category, SUM(amount) AS total FROM movements '
      "WHERE user_id = ? AND type = 'expense' AND date >= ? AND date < ? "
      'GROUP BY category ORDER BY total DESC',
      [userId, range.start, range.end],
    );
    final categoryTotals = [
      for (final row in categories)
        CategoryTotal(
          row['category'] as String,
          (row['total'] as num).toDouble(),
        ),
    ];

    final savings = (await db.rawQuery(
      'SELECT SUM(amount) AS total FROM savings_contributions '
      'WHERE user_id = ? AND date >= ? AND date < ?',
      [userId, range.start, range.end],
    )).first;

    final goals = (await db.rawQuery(
      'SELECT COUNT(*) AS count, '
      'SUM(CASE WHEN saved_amount >= target_amount THEN 1 ELSE 0 END) '
      'AS completed, SUM(saved_amount) AS saved, '
      'SUM(target_amount) AS target FROM savings_goals WHERE user_id = ?',
      [userId],
    )).first;

    double number(Object? value) => (value as num?)?.toDouble() ?? 0.0;

    return MonthlySummary(
      month: startOfMonth(month),
      grossIncome: number(income['gross']),
      deductions: number(income['deductions']),
      netIncome: number(income['net']),
      totalExpenses: categoryTotals.fold(0.0, (sum, c) => sum + c.total),
      netSavings: number(savings['total']),
      categoryTotals: categoryTotals,
      goalCount: (goals['count'] as int?) ?? 0,
      completedGoals: (goals['completed'] as int?) ?? 0,
      totalSaved: number(goals['saved']),
      totalGoalAmount: number(goals['target']),
    );
  }

  /// Recomendaciones concretas a partir de los números del mes.
  List<String> recommendations(MonthlySummary summary) {
    final net = summary.netIncome;
    final label = monthLabel(summary.month).toLowerCase();

    if (net <= 0) {
      return [
        'Registra tus ingresos de $label para calcular tu presupuesto y '
            'recibir recomendaciones.',
      ];
    }

    final tips = <String>[];
    final expenseShare = summary.totalExpenses / net * 100;

    if (summary.totalExpenses > net) {
      tips.add(
        'Tus gastos superan tus ingresos netos por '
        '${formatMoney(summary.totalExpenses - net)}. Revisa los gastos que '
        'puedes aplazar y prioriza los necesarios.',
      );
    } else if (expenseShare >= 80) {
      tips.add(
        'Tus gastos ya son el ${expenseShare.toStringAsFixed(0)} % de tus '
        'ingresos netos. Revisa si puedes reducir algunos gastos no esenciales.',
      );
    } else {
      tips.add(
        'Tus gastos son el ${expenseShare.toStringAsFixed(0)} % de tus '
        'ingresos netos. Vas bien; sigue registrando tus movimientos.',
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

    final available = summary.availableMoney;
    if (available > 0) {
      tips.add(
        'Te quedan ${formatMoney(available)} disponibles. '
        '${summary.suggestedSavings > 0 ? 'Podrías apartar ${formatMoney(summary.suggestedSavings)} para llegar al 20 % de ahorro.' : 'Ya apartaste el 20 % recomendado para ahorro.'}',
      );
    } else if (available < 0) {
      tips.add(
        'Tu balance del mes es negativo (${formatMoney(available)}). Evita '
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
