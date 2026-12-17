import '../database/database_helper.dart';
import '../models/income.dart';
import '../utils/app_exception.dart';
import '../utils/input_limits.dart';
import 'crypto/data_vault.dart';

/// Ingresos. Descripción y valores se guardan cifrados en `data`; en claro
/// queda solo el mes, para filtrar.
class IncomeService {
  final DatabaseHelper _helper = DatabaseHelper.instance;

  static const String _table = 'monthly_income';

  void _validate(
    String month,
    String description,
    double grossIncome,
    double deductions,
  ) {
    InputLimits.checkMonth(month);
    InputLimits.check(
      description.trim(),
      InputLimits.description,
      'La descripción',
    );
    if (grossIncome <= 0 ||
        deductions < 0 ||
        !grossIncome.isFinite ||
        !deductions.isFinite) {
      throw ArgumentError('Los valores ingresados no son válidos.');
    }

    if (deductions > grossIncome) {
      throw ArgumentError(
        'Las deducciones no pueden superar el ingreso bruto.',
      );
    }
  }

  Map<String, Object?> _row(
    int userId,
    String month,
    String description,
    double grossIncome,
    double deductions,
  ) => {
    'month': month,
    'description': '',
    'gross_income': 0,
    'deductions': 0,
    'net_income': 0,
    'data': DataVault.cipherFor(userId).encryptJson({
      'description': description.trim(),
      'gross_income': grossIncome,
      'deductions': deductions,
      'net_income': grossIncome - deductions,
    }, _table),
  };

  /// Registra un ingreso. Un mismo mes puede tener varios ingresos
  /// (salario, trabajos extra...); nunca se reemplaza uno existente.
  Future<int> saveIncome({
    required int userId,
    required String month,
    required double grossIncome,
    required double deductions,
    String description = '',
  }) async {
    _validate(month, description, grossIncome, deductions);
    final db = await _helper.database;

    return db.insert(_table, {
      'user_id': userId,
      ..._row(userId, month, description, grossIncome, deductions),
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
    _validate(month, description, grossIncome, deductions);
    final db = await _helper.database;

    final updated = await db.update(
      _table,
      _row(userId, month, description, grossIncome, deductions),
      where: 'id = ? AND user_id = ?',
      whereArgs: [incomeId, userId],
    );

    if (updated == 0) {
      throw const AppException('No se encontró este ingreso.');
    }
  }

  Future<void> deleteIncome({
    required int userId,
    required int incomeId,
  }) async {
    final db = await _helper.database;
    final deleted = await db.delete(
      _table,
      where: 'id = ? AND user_id = ?',
      whereArgs: [incomeId, userId],
    );

    if (deleted == 0) {
      throw const AppException('No se encontró este ingreso.');
    }
  }

  /// Descifra una fila de `monthly_income`.
  static Income decode(int userId, Map<String, Object?> row) {
    final data = DataVault.cipherFor(userId).decryptJson(row['data'], _table);
    double number(String key) => (data[key] as num).toDouble();
    return Income(
      id: row['id'] as int,
      month: row['month'] as String,
      description: (data['description'] as String?) ?? '',
      grossIncome: number('gross_income'),
      deductions: number('deductions'),
      netIncome: number('net_income'),
    );
  }

  /// Ingresos del usuario, del mes más reciente al más antiguo. Con
  /// [month] se limita a ese mes.
  Future<List<Income>> getIncomes(int userId, {String? month}) async {
    final db = await _helper.database;

    final rows = await db.query(
      _table,
      where: month == null ? 'user_id = ?' : 'user_id = ? AND month = ?',
      whereArgs: [userId, ?month],
      orderBy: 'month DESC, id DESC',
    );
    return [for (final row in rows) decode(userId, row)];
  }

  /// Ingreso neto total registrado en un mes (suma de todos sus ingresos).
  Future<double> getMonthNetTotal(int userId, String month) async {
    final incomes = await getIncomes(userId, month: month);
    return incomes.fold<double>(0.0, (sum, i) => sum + i.netIncome);
  }
}
