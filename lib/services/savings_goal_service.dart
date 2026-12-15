import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';
import '../models/savings_goal.dart';
import '../utils/dates.dart';
import '../utils/money.dart';

class SavingsGoalService {
  final DatabaseHelper _helper = DatabaseHelper.instance;

  /// Los montos se comparan en centavos para evitar errores de redondeo
  /// de `double` (por ejemplo, 0.1 + 0.2 > 0.3).
  static int _cents(double value) => (value * 100).round();

  void _validateGoal(String title, double targetAmount) {
    if (title.trim().isEmpty) {
      throw ArgumentError('Escribe el nombre de la meta.');
    }
    if (targetAmount <= 0) {
      throw ArgumentError('El objetivo debe ser mayor que cero.');
    }
  }

  Future<int> createGoal({
    required int userId,
    required String title,
    required double targetAmount,
    required DateTime targetDate,
  }) async {
    _validateGoal(title, targetAmount);
    final db = await _helper.database;

    return db.insert('savings_goals', {
      'user_id': userId,
      'title': title.trim(),
      'target_amount': targetAmount,
      'saved_amount': 0.0,
      'target_date': dateKey(targetDate),
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> updateGoal({
    required int userId,
    required int goalId,
    required String title,
    required double targetAmount,
    required DateTime targetDate,
  }) async {
    _validateGoal(title, targetAmount);
    final goal = await getGoal(userId, goalId);

    if (_cents(targetAmount) < _cents(goal.savedAmount)) {
      throw ArgumentError(
        'El objetivo no puede ser menor que el dinero ya ahorrado.',
      );
    }

    final db = await _helper.database;
    await db.update(
      'savings_goals',
      {
        'title': title.trim(),
        'target_amount': targetAmount,
        'target_date': dateKey(targetDate),
      },
      where: 'id = ? AND user_id = ?',
      whereArgs: [goalId, userId],
    );
  }

  /// Borra la meta y su historial de aportes.
  Future<void> deleteGoal({required int userId, required int goalId}) async {
    final db = await _helper.database;
    await db.transaction((txn) async {
      await txn.delete(
        'savings_contributions',
        where: 'goal_id = ? AND user_id = ?',
        whereArgs: [goalId, userId],
      );
      final deleted = await txn.delete(
        'savings_goals',
        where: 'id = ? AND user_id = ?',
        whereArgs: [goalId, userId],
      );
      if (deleted == 0) {
        throw Exception('No se encontró esta meta de ahorro.');
      }
    });
  }

  Future<List<SavingsGoal>> getGoals(int userId) async {
    final db = await _helper.database;
    final rows = await db.query(
      'savings_goals',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'target_date ASC',
    );
    return rows.map(SavingsGoal.fromMap).toList();
  }

  Future<SavingsGoal> getGoal(int userId, int goalId) async {
    final db = await _helper.database;
    final rows = await db.query(
      'savings_goals',
      where: 'id = ? AND user_id = ?',
      whereArgs: [goalId, userId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw Exception('No se encontró esta meta de ahorro.');
    }
    return SavingsGoal.fromMap(rows.first);
  }

  /// Registra dinero ahorrado en una meta.
  Future<void> addSavings({
    required int userId,
    required int goalId,
    required double amount,
    DateTime? date,
  }) async {
    if (amount <= 0) {
      throw ArgumentError('El aporte debe ser mayor que cero.');
    }
    final goal = await getGoal(userId, goalId);
    final missing = _cents(goal.targetAmount) - _cents(goal.savedAmount);
    if (_cents(amount) > missing) {
      throw ArgumentError(
        'El aporte supera lo que falta para completar la meta '
        '(faltan ${formatMoney(missing / 100)}).',
      );
    }
    await _insertMovement(userId, goalId, amount, date ?? DateTime.now());
  }

  /// Saca dinero de una meta (por ejemplo, para una emergencia).
  Future<void> withdrawSavings({
    required int userId,
    required int goalId,
    required double amount,
    DateTime? date,
  }) async {
    if (amount <= 0) {
      throw ArgumentError('El retiro debe ser mayor que cero.');
    }
    final goal = await getGoal(userId, goalId);
    if (_cents(amount) > _cents(goal.savedAmount)) {
      throw ArgumentError('No puedes retirar más de lo que has ahorrado.');
    }
    await _insertMovement(userId, goalId, -amount, date ?? DateTime.now());
  }

  /// Elimina un aporte o retiro registrado por error.
  Future<void> deleteContribution({
    required int userId,
    required int contributionId,
  }) async {
    final db = await _helper.database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'savings_contributions',
        where: 'id = ? AND user_id = ?',
        whereArgs: [contributionId, userId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw Exception('No se encontró este movimiento.');
      }
      final goalId = rows.first['goal_id'] as int;
      await txn.delete(
        'savings_contributions',
        where: 'id = ?',
        whereArgs: [contributionId],
      );
      final saved = await _sumFor(txn, goalId);
      if (_cents(saved) < 0) {
        throw ArgumentError(
          'No se puede eliminar: el ahorro de la meta quedaría negativo. '
          'Elimina primero los retiros.',
        );
      }
      await _storeSaved(txn, goalId, saved);
    });
  }

  Future<List<SavingsContribution>> getContributions(
    int userId,
    int goalId,
  ) async {
    final db = await _helper.database;
    final rows = await db.query(
      'savings_contributions',
      where: 'goal_id = ? AND user_id = ?',
      whereArgs: [goalId, userId],
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(SavingsContribution.fromMap).toList();
  }

  /// Dinero apartado para metas en un mes (aportes menos retiros).
  Future<double> getMonthlyNetSavings(int userId, DateTime month) async {
    final db = await _helper.database;
    final range = monthDateRange(month);
    final result = await db.rawQuery(
      'SELECT SUM(amount) AS total FROM savings_contributions '
      'WHERE user_id = ? AND date >= ? AND date < ?',
      [userId, range.start, range.end],
    );
    return (result.first['total'] as num?)?.toDouble() ?? 0.0;
  }

  Future<void> _insertMovement(
    int userId,
    int goalId,
    double amount,
    DateTime date,
  ) async {
    final db = await _helper.database;
    await db.transaction((txn) async {
      await txn.insert('savings_contributions', {
        'user_id': userId,
        'goal_id': goalId,
        'amount': amount,
        'date': dateKey(date),
      });
      await _storeSaved(txn, goalId, await _sumFor(txn, goalId));
    });
  }

  static Future<double> _sumFor(DatabaseExecutor txn, int goalId) async {
    final result = await txn.rawQuery(
      'SELECT SUM(amount) AS total FROM savings_contributions '
      'WHERE goal_id = ?',
      [goalId],
    );
    return (result.first['total'] as num?)?.toDouble() ?? 0.0;
  }

  /// `saved_amount` se guarda redondeado a centavos y siempre igual a la
  /// suma del historial.
  static Future<void> _storeSaved(
    DatabaseExecutor txn,
    int goalId,
    double saved,
  ) async {
    await txn.update(
      'savings_goals',
      {'saved_amount': _cents(saved) / 100},
      where: 'id = ?',
      whereArgs: [goalId],
    );
  }
}
