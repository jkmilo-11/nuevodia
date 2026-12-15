import '../database/database_helper.dart';
import '../models/income.dart';

class IncomeService {
  final DatabaseHelper _helper = DatabaseHelper.instance;

  void _validate(double grossIncome, double deductions) {
    if (grossIncome <= 0 || deductions < 0) {
      throw ArgumentError('Los valores ingresados no son válidos.');
    }

    if (deductions > grossIncome) {
      throw ArgumentError(
        'Las deducciones no pueden superar el ingreso bruto.',
      );
    }
  }

  /// Registra un ingreso. Un mismo mes puede tener varios ingresos
  /// (salario, trabajos extra...); nunca se reemplaza uno existente.
  Future<int> saveIncome({
    required int userId,
    required String month,
    required double grossIncome,
    required double deductions,
    String description = '',
  }) async {
    _validate(grossIncome, deductions);
    final db = await _helper.database;

    return db.insert('monthly_income', {
      'user_id': userId,
      'month': month,
      'description': description.trim(),
      'gross_income': grossIncome,
      'deductions': deductions,
      'net_income': grossIncome - deductions,
    });
  }

  Future<void> updateIncome({
    required int userId,
    required int incomeId,
    required String month,
    required double grossIncome,
    required double deductions,
    String description = '',
  }) async {
    _validate(grossIncome, deductions);
    final db = await _helper.database;

    final updated = await db.update(
      'monthly_income',
      {
        'month': month,
        'description': description.trim(),
        'gross_income': grossIncome,
        'deductions': deductions,
        'net_income': grossIncome - deductions,
      },
      where: 'id = ? AND user_id = ?',
      whereArgs: [incomeId, userId],
    );

    if (updated == 0) {
      throw Exception('No se encontró este ingreso.');
    }
  }

  Future<void> deleteIncome({
    required int userId,
    required int incomeId,
  }) async {
    final db = await _helper.database;
    final deleted = await db.delete(
      'monthly_income',
      where: 'id = ? AND user_id = ?',
      whereArgs: [incomeId, userId],
    );

    if (deleted == 0) {
      throw Exception('No se encontró este ingreso.');
    }
  }

  /// Ingresos del usuario, del mes más reciente al más antiguo. Con
  /// [month] se limita a ese mes.
  Future<List<Income>> getIncomes(int userId, {String? month}) async {
    final db = await _helper.database;

    final rows = await db.query(
      'monthly_income',
      where: month == null ? 'user_id = ?' : 'user_id = ? AND month = ?',
      whereArgs: [userId, ?month],
      orderBy: 'month DESC, id DESC',
    );
    return rows.map(Income.fromMap).toList();
  }

  /// Ingreso neto total registrado en un mes (suma de todos sus ingresos).
  Future<double> getMonthNetTotal(int userId, String month) async {
    final db = await _helper.database;
    final result = await db.rawQuery(
      'SELECT SUM(net_income) AS total FROM monthly_income '
      'WHERE user_id = ? AND month = ?',
      [userId, month],
    );
    return (result.first['total'] as num?)?.toDouble() ?? 0.0;
  }
}
