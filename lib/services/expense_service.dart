import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';
import '../models/expense.dart';
import '../models/wallet.dart';
import '../utils/app_exception.dart';
import '../utils/dates.dart';
import '../utils/input_limits.dart';
import 'crypto/data_vault.dart';

/// Gastos. Todo lo demás se guarda cifrado en `data`;
/// en claro quedan solo la fecha y el tipo de movimiento, para filtrar.
class ExpenseService {
  final DatabaseHelper _helper = DatabaseHelper.instance;

  static const String _table = 'movements';

  static void validate(
    String category,
    String description,
    double amount,
    DateTime date, [
    String wallet = '',
  ]) {
    InputLimits.check(wallet.trim(), InputLimits.wallet, 'El tipo de dinero');
    if (amount <= 0 || !amount.isFinite) {
      throw ArgumentError('El valor del gasto debe ser mayor que cero.');
    }
    if (category.trim().isEmpty || description.trim().isEmpty) {
      throw ArgumentError('Completa todos los campos.');
    }
    InputLimits.check(category.trim(), InputLimits.goalTitle, 'La categoría');
    InputLimits.check(
      description.trim(),
      InputLimits.description,
      'La descripción',
    );
    if (isFutureDay(date)) {
      throw ArgumentError('La fecha del gasto no puede ser futura.');
    }
  }

  Map<String, Object?> _row(
    int userId,
    String category,
    String description,
    double amount,
    DateTime date,
    String wallet,
  ) => {
    'category': '',
    'description': null,
    'amount': 0,
    'date': dateKey(date),
    'data': DataVault.cipherFor(userId).encryptJson({
      'category': category,
      'description': description.trim(),
      'amount': amount,
      'wallet': Wallet.canonical(wallet),
    }, _table),
  };

  /// Registra un gasto. Con [txn] lo hace dentro de esa transacción.
  Future<int> saveExpense({
    required int userId,
    required String category,
    required String description,
    required double amount,
    required DateTime date,
    String wallet = '',
    DatabaseExecutor? txn,
  }) async {
    validate(category, description, amount, date, wallet);
    final db = txn ?? await _helper.database;

    return db.insert(_table, {
      'user_id': userId,
      'type': 'expense',
      ..._row(userId, category, description, amount, date, wallet),
    });
  }

  Future<void> updateExpense({
    required int userId,
    required int expenseId,
    required String category,
    required String description,
    required double amount,
    required DateTime date,
    required String wallet,
  }) async {
    validate(category, description, amount, date, wallet);
    final db = await _helper.database;
    final updated = await db.update(
      _table,
      _row(userId, category, description, amount, date, wallet),
      where: 'id = ? AND user_id = ? AND type = ?',
      whereArgs: [expenseId, userId, 'expense'],
    );

    if (updated == 0) {
      throw const AppException('No se encontró este gasto.');
    }
  }

  Future<void> deleteExpense({
    required int userId,
    required int expenseId,
  }) async {
    final db = await _helper.database;
    final deleted = await db.delete(
      _table,
      where: 'id = ? AND user_id = ? AND type = ?',
      whereArgs: [expenseId, userId, 'expense'],
    );

    if (deleted == 0) {
      throw const AppException('No se encontró este gasto.');
    }
  }

  /// Descifra una fila de `movements`.
  static Expense decode(int userId, Map<String, Object?> row) {
    final data = DataVault.cipherFor(userId).decryptJson(row['data'], _table);
    return Expense(
      id: row['id'] as int,
      category: data['category'] as String,
      description: (data['description'] as String?) ?? '',
      amount: (data['amount'] as num).toDouble(),
      date: DateTime.parse(row['date'] as String),
      wallet: (data['wallet'] as String?) ?? '',
    );
  }

  /// Gastos de un mes, del más reciente al más antiguo.
  Future<List<Expense>> getExpenses(int userId, DateTime month) async {
    final db = await _helper.database;
    final range = monthDateRange(month);

    final rows = await db.query(
      _table,
      where: 'user_id = ? AND type = ? AND date >= ? AND date < ?',
      whereArgs: [userId, 'expense', range.start, range.end],
      orderBy: 'date DESC, id DESC',
    );
    return [for (final row in rows) decode(userId, row)];
  }

  /// Todos los gastos, del más antiguo al más reciente (para el respaldo).
  Future<List<Expense>> getAllExpenses(int userId) async {
    final db = await _helper.database;
    final rows = await db.query(
      _table,
      where: 'user_id = ? AND type = ?',
      whereArgs: [userId, 'expense'],
      orderBy: 'date, id',
    );
    return [for (final row in rows) decode(userId, row)];
  }
}
