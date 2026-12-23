import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';
import '../models/income.dart';
import '../models/wallet.dart';
import '../utils/app_exception.dart';
import '../utils/dates.dart';
import '../utils/input_limits.dart';
import 'crypto/data_vault.dart';

/// Ingresos, cada uno con su fecha. Tipo, descripción, valor y tipo de
/// dinero se guardan cifrados en `data`; en claro quedan la fecha y el mes, para filtrar.
class IncomeService {
  final DatabaseHelper _helper = DatabaseHelper.instance;

  static const String _table = 'monthly_income';

  static void validate(
    String description,
    double amount,
    DateTime date, [
    String wallet = '',
  ]) {
    InputLimits.check(wallet.trim(), InputLimits.wallet, 'El tipo de dinero');
    InputLimits.check(
      description.trim(),
      InputLimits.description,
      'La descripción',
    );
    if (amount <= 0 || !amount.isFinite) {
      throw ArgumentError('El valor del ingreso debe ser mayor que cero.');
    }
    if (isFutureDay(date)) {
      throw ArgumentError('La fecha del ingreso no puede ser futura.');
    }
  }

  static Map<String, Object?> _row(
    int userId,
    DateTime date,
    IncomeType type,
    String description,
    double amount,
    String wallet,
  ) => {
    'date': dateKey(date),
    'month': monthKey(date),
    // Columnas de versiones anteriores: se dejan vacías.
    'description': '',
    'gross_income': 0,
    'deductions': 0,
    'net_income': 0,
    'data': DataVault.cipherFor(userId).encryptJson({
      'type': type.name,
      'description': description.trim(),
      'amount': amount,
      'wallet': Wallet.canonical(wallet),
    }, _table),
  };

  /// Registra un ingreso. Con [txn] lo hace dentro de esa transacción.
  Future<int> saveIncome({
    required int userId,
    required DateTime date,
    required double amount,
    IncomeType type = IncomeType.active,
    String description = '',
    String wallet = '',
    DatabaseExecutor? txn,
  }) async {
    validate(description, amount, date, wallet);
    final db = txn ?? await _helper.database;

    return db.insert(_table, {
      'user_id': userId,
      ..._row(userId, date, type, description, amount, wallet),
    });
  }

  Future<void> updateIncome({
    required int userId,
    required int incomeId,
    required DateTime date,
    required double amount,
    required IncomeType type,
    required String wallet,
    String description = '',
  }) async {
    validate(description, amount, date, wallet);
    final db = await _helper.database;

    final updated = await db.update(
      _table,
      _row(userId, date, type, description, amount, wallet),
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

  /// Descifra una fila de `monthly_income`. Los ingresos guardados antes de
  /// la versión 2 tenían bruto, deducciones y neto: cuenta el neto.
  static Income decode(int userId, Map<String, Object?> row) {
    final data = DataVault.cipherFor(userId).decryptJson(row['data'], _table);
    return Income(
      id: row['id'] as int,
      date: DateTime.parse(row['date'] as String),
      type: IncomeType.fromName(data['type']),
      description: (data['description'] as String?) ?? '',
      wallet: (data['wallet'] as String?) ?? '',
      amount: ((data['amount'] ?? data['net_income']) as num).toDouble(),
    );
  }

  /// Ingresos del usuario, del más reciente al más antiguo. Con [month] se
  /// limita a ese mes.
  Future<List<Income>> getIncomes(int userId, {DateTime? month}) async {
    final db = await _helper.database;
    final range = month == null ? null : monthDateRange(month);

    final rows = await db.query(
      _table,
      where: range == null
          ? 'user_id = ?'
          : 'user_id = ? AND date >= ? AND date < ?',
      whereArgs: [
        userId,
        if (range != null) ...[range.start, range.end],
      ],
      orderBy: 'date DESC, id DESC',
    );
    return [for (final row in rows) decode(userId, row)];
  }
}
