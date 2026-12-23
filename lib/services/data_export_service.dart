import '../models/income.dart';
import '../utils/dates.dart';
import 'balance_service.dart';
import 'expense_service.dart';
import 'income_service.dart';
import 'savings_goal_service.dart';

/// Genera un respaldo en CSV con todos los datos de un usuario. Se puede
/// volver a cargar con `DataImportService`.
///
/// Se usa `;` como separador y coma decimal para que Excel en español
/// abra el archivo con las columnas y los números correctos.
/// Nombres de la columna "Tipo" del respaldo.
abstract final class BackupRow {
  static const List<String> header = [
    'Tipo',
    'Fecha',
    'Categoría o meta',
    'Descripción',
    'Monto',
    'Tipo de dinero',
  ];

  /// Columnas que trae cualquier respaldo; la del tipo de dinero llegó en la
  /// versión 2.2.
  static const int requiredColumns = 5;
  static const String opening = 'Saldo inicial';
  static const String activeIncome = 'Ingreso activo';
  static const String passiveIncome = 'Ingreso pasivo';

  /// Ingresos en los respaldos de la versión 1, con el mes en vez del día.
  static const String legacyIncome = 'Ingreso neto';
  static const String expense = 'Gasto';
  static const String goal = 'Meta de ahorro (objetivo)';
  static const String deposit = 'Aporte a meta';
  static const String withdrawal = 'Retiro de meta';
}

class DataExportService {
  Future<String> buildCsv(int userId) async {
    final rows = <List<String>>[BackupRow.header];

    final opening = await BalanceService().getOpeningBalance(userId);
    if (opening > 0) {
      rows.add([BackupRow.opening, '', '', '', _number(opening)]);
    }

    final incomes = (await IncomeService().getIncomes(userId)).reversed
        .toList();
    for (final income in incomes) {
      rows.add([
        income.type == IncomeType.passive
            ? BackupRow.passiveIncome
            : BackupRow.activeIncome,
        dateKey(income.date),
        '',
        _text(income.description),
        _number(income.amount),
        _text(income.wallet),
      ]);
    }

    final expenses = await ExpenseService().getAllExpenses(userId);
    for (final expense in expenses) {
      rows.add([
        BackupRow.expense,
        dateKey(expense.date),
        _text(expense.category),
        _text(expense.description),
        _number(expense.amount),
        _text(expense.wallet),
      ]);
    }

    final goalService = SavingsGoalService();
    final goals = (await goalService.getGoals(userId)).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    for (final goal in goals) {
      final title = _text(goal.title);
      rows.add([
        BackupRow.goal,
        dateKey(goal.targetDate),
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
          movement.isWithdrawal ? BackupRow.withdrawal : BackupRow.deposit,
          dateKey(movement.date),
          title,
          '',
          _number(movement.amount),
        ]);
      }
    }

    return [
      for (final row in rows)
        [
          for (var i = 0; i < BackupRow.header.length; i++)
            i < row.length ? _escape(row[i]) : '',
        ].join(';'),
    ].join('\r\n');
  }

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
