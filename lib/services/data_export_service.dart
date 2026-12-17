import 'expense_service.dart';
import 'income_service.dart';
import 'savings_goal_service.dart';

/// Genera un respaldo en CSV con todos los datos de un usuario.
///
/// Se usa `;` como separador y coma decimal para que Excel en español
/// abra el archivo con las columnas y los números correctos.
class DataExportService {
  Future<String> buildCsv(int userId) async {
    final rows = <List<String>>[
      ['Tipo', 'Fecha', 'Categoría o meta', 'Descripción', 'Monto'],
    ];

    final incomes = (await IncomeService().getIncomes(userId)).reversed
        .toList();
    for (final income in incomes) {
      rows.add([
        'Ingreso neto',
        income.month,
        '',
        _text(income.description),
        _number(income.netIncome),
      ]);
    }

    final expenses = await ExpenseService().getAllExpenses(userId);
    for (final expense in expenses) {
      rows.add([
        'Gasto',
        _date(expense.date),
        _text(expense.category),
        _text(expense.description),
        _number(expense.amount),
      ]);
    }

    final goalService = SavingsGoalService();
    final goals = (await goalService.getGoals(userId)).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    for (final goal in goals) {
      final title = _text(goal.title);
      rows.add([
        'Meta de ahorro (objetivo)',
        _date(goal.targetDate),
        title,
        '',
        _number(goal.targetAmount),
      ]);
      final movements = (await goalService.getContributions(
        userId,
        goal.id,
      )).reversed;
      for (final movement in movements) {
        rows.add([
          movement.isWithdrawal ? 'Retiro de meta' : 'Aporte a meta',
          _date(movement.date),
          title,
          '',
          _number(movement.amount),
        ]);
      }
    }

    return rows.map((row) => row.map(_escape).join(';')).join('\r\n');
  }

  static String _date(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static String _number(double number) {
    final text = number == number.roundToDouble()
        ? number.toStringAsFixed(0)
        : number.toStringAsFixed(2);
    return text.replaceAll('.', ',');
  }

  /// Un texto que empieza por `=`, `+`, `-`, `@`, tabulador o retorno de
  /// carro se convierte en fórmula al abrir el CSV en Excel o Sheets. Se
  /// antepone una comilla simple para que se vea como texto. Solo se aplica
  /// a columnas de texto: los montos negativos (retiros) son legítimos.
  static String _text(String value) {
    if (value.isNotEmpty && '=+-@\t\r'.contains(value[0])) {
      return "'$value";
    }
    return value;
  }

  static String _escape(String value) {
    if (value.contains(RegExp(r'[;"\r\n]'))) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
