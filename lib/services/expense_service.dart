import '../database/database_helper.dart';
import '../models/expense.dart';
import '../utils/dates.dart';

class ExpenseService {
  final DatabaseHelper _helper = DatabaseHelper.instance;

  void _validate(
    String category,
    String description,
    double amount,
    DateTime date,
  ) {
    if (amount <= 0) {
      throw ArgumentError('El valor del gasto debe ser mayor que cero.');
    }
    if (category.trim().isEmpty || description.trim().isEmpty) {
      throw ArgumentError('Completa todos los campos.');
    }
    final today = DateTime.now();
    if (date.isAfter(
      DateTime(today.year, today.month, today.day, 23, 59, 59),
    )) {
      throw ArgumentError('La fecha del gasto no puede ser futura.');
    }
  }

  Future<int> saveExpense({
    required int userId,
    required String category,
    required String description,
    required double amount,
    required DateTime date,
  }) async {
    _validate(category, description, amount, date);
    final db = await _helper.database;

    return db.insert('movements', {
      'user_id': userId,
      'type': 'expense',
      'category': category,
      'description': description.trim(),
      'amount': amount,
      'date': dateKey(date),
    });
  }

  Future<void> updateExpense({
    required int userId,
    required int expenseId,
    required String category,
    required String description,
    required double amount,
    required DateTime date,
  }) async {
    _validate(category, description, amount, date);
    final db = await _helper.database;
    final updated = await db.update(
      'movements',
      {
        'category': category,
        'description': description.trim(),
        'amount': amount,
        'date': dateKey(date),
      },
      where: 'id = ? AND user_id = ? AND type = ?',
      whereArgs: [expenseId, userId, 'expense'],
    );

    if (updated == 0) {
      throw Exception('No se encontró este gasto.');
    }
  }

  Future<void> deleteExpense({
    required int userId,
    required int expenseId,
  }) async {
    final db = await _helper.database;
    final deleted = await db.delete(
      'movements',
      where: 'id = ? AND user_id = ? AND type = ?',
      whereArgs: [expenseId, userId, 'expense'],
    );

    if (deleted == 0) {
      throw Exception('No se encontró este gasto.');
    }
  }

  /// Gastos de un mes, del más reciente al más antiguo.
  Future<List<Expense>> getExpenses(int userId, DateTime month) async {
    final db = await _helper.database;
    final range = monthDateRange(month);

    final rows = await db.query(
      'movements',
      where: 'user_id = ? AND type = ? AND date >= ? AND date < ?',
      whereArgs: [userId, 'expense', range.start, range.end],
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(Expense.fromMap).toList();
  }

  /// Total gastado en un mes.
  Future<double> getMonthlyTotal(int userId, DateTime month) async {
    final db = await _helper.database;
    final range = monthDateRange(month);

    final result = await db.rawQuery(
      'SELECT SUM(amount) AS total FROM movements '
      'WHERE user_id = ? AND type = ? AND date >= ? AND date < ?',
      [userId, 'expense', range.start, range.end],
    );

    return (result.first['total'] as num?)?.toDouble() ?? 0.0;
  }
}
