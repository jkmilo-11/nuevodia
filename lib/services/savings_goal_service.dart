import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';
import '../models/savings_goal.dart';
import '../utils/app_exception.dart';
import '../utils/dates.dart';
import '../utils/input_limits.dart';
import '../utils/money.dart';
import 'crypto/data_vault.dart';

/// Metas de ahorro y su historial. Título y montos se guardan cifrados en
/// `data`; en claro quedan las fechas.
class SavingsGoalService {
  final DatabaseHelper _helper = DatabaseHelper.instance;

  static const String _goals = 'savings_goals';
  static const String _contributions = 'savings_contributions';

  /// Los montos se comparan en centavos para evitar errores de redondeo
  /// de `double` (por ejemplo, 0.1 + 0.2 > 0.3).
  static int _cents(double value) => (value * 100).round();

  static void validateGoal(String title, double targetAmount) {
    if (title.trim().isEmpty) {
      throw ArgumentError('Escribe el nombre de la meta.');
    }
    InputLimits.check(
      title.trim(),
      InputLimits.goalTitle,
      'El nombre de la meta',
    );
    if (targetAmount <= 0 || !targetAmount.isFinite) {
      throw ArgumentError('El objetivo debe ser mayor que cero.');
    }
  }

  static Map<String, Object?> _goalData(
    String title,
    double targetAmount,
    double savedAmount,
  ) => {
    'title': title.trim(),
    'target_amount': targetAmount,
    'saved_amount': savedAmount,
  };

  /// Descifra una fila de `savings_goals`.
  static SavingsGoal decodeGoal(int userId, Map<String, Object?> row) {
    final data = DataVault.cipherFor(userId).decryptJson(row['data'], _goals);
    return SavingsGoal(
      id: row['id'] as int,
      title: data['title'] as String,
      targetAmount: (data['target_amount'] as num).toDouble(),
      savedAmount: (data['saved_amount'] as num).toDouble(),
      targetDate: DateTime.parse(row['target_date'] as String),
    );
  }

  /// Descifra una fila de `savings_contributions`.
  static SavingsContribution decodeContribution(
    int userId,
    Map<String, Object?> row,
  ) {
    final data = DataVault.cipherFor(userId)
        .decryptJson(row['data'], _contributions);
    return SavingsContribution(
      id: row['id'] as int,
      goalId: row['goal_id'] as int,
      amount: (data['amount'] as num).toDouble(),
      date: DateTime.parse(row['date'] as String),
    );
  }

  Future<int> createGoal({
    required int userId,
    required String title,
    required double targetAmount,
    required DateTime targetDate,
    DatabaseExecutor? txn,
  }) async {
    validateGoal(title, targetAmount);
    final db = txn ?? await _helper.database;

    return db.insert(_goals, {
      'user_id': userId,
      'title': '',
      'target_amount': 0,
      'saved_amount': 0,
      'data': DataVault.cipherFor(userId)
          .encryptJson(_goalData(title, targetAmount, 0), _goals),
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
    validateGoal(title, targetAmount);
    final goal = await getGoal(userId, goalId);

    if (_cents(targetAmount) < _cents(goal.savedAmount)) {
      throw ArgumentError(
        'El objetivo no puede ser menor que el dinero ya ahorrado.',
      );
    }

    final db = await _helper.database;
    await db.update(
      _goals,
      {
        'data': DataVault.cipherFor(
          userId,
        ).encryptJson(_goalData(title, targetAmount, goal.savedAmount), _goals),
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
        _contributions,
        where: 'goal_id = ? AND user_id = ?',
        whereArgs: [goalId, userId],
      );
      final deleted = await txn.delete(
        _goals,
        where: 'id = ? AND user_id = ?',
        whereArgs: [goalId, userId],
      );
      if (deleted == 0) {
        throw AppException('No se encontró esta meta de ahorro.');
      }
    });
  }

  Future<List<SavingsGoal>> getGoals(int userId) async {
    final db = await _helper.database;
    final rows = await db.query(
      _goals,
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'target_date ASC',
    );
    return [for (final row in rows) decodeGoal(userId, row)];
  }

  Future<SavingsGoal> getGoal(int userId, int goalId) async {
    final db = await _helper.database;
    final rows = await db.query(
      _goals,
      where: 'id = ? AND user_id = ?',
      whereArgs: [goalId, userId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw AppException('No se encontró esta meta de ahorro.');
    }
    return decodeGoal(userId, rows.first);
  }

  /// Registra dinero ahorrado en una meta.
  Future<void> addSavings({
    required int userId,
    required int goalId,
    required double amount,
    DateTime? date,
  }) async {
    if (amount <= 0 || !amount.isFinite) {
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
    if (amount <= 0 || !amount.isFinite) {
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
        _contributions,
        where: 'id = ? AND user_id = ?',
        whereArgs: [contributionId, userId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw AppException('No se encontró este movimiento.');
      }
      final goalId = rows.first['goal_id'] as int;
      await txn.delete(
        _contributions,
        where: 'id = ?',
        whereArgs: [contributionId],
      );
      final saved = await _sumFor(txn, userId, goalId);
      if (_cents(saved) < 0) {
        throw ArgumentError(
          'No se puede eliminar: el ahorro de la meta quedaría negativo. '
          'Elimina primero los retiros.',
        );
      }
      await _storeSaved(txn, userId, goalId, saved);
    });
  }

  Future<List<SavingsContribution>> getContributions(
    int userId,
    int goalId,
  ) async {
    final db = await _helper.database;
    final rows = await db.query(
      _contributions,
      where: 'goal_id = ? AND user_id = ?',
      whereArgs: [goalId, userId],
      orderBy: 'date DESC, id DESC',
    );
    return [for (final row in rows) decodeContribution(userId, row)];
  }

  /// Aportes y retiros de todas las metas.
  Future<List<SavingsContribution>> getAllContributions(int userId) async {
    final db = await _helper.database;
    final rows = await db.query(
      _contributions,
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    return [for (final row in rows) decodeContribution(userId, row)];
  }

  /// Agrega aportes y retiros de un respaldo dentro de [txn]. Se comprueba
  /// el resultado y no cada paso, porque el historial puede no estar en el
  /// orden en que se registró.
  Future<void> importContributions(
    DatabaseExecutor txn, {
    required int userId,
    required int goalId,
    required List<({double amount, DateTime date})> movements,
  }) async {
    for (final movement in movements) {
      await _insertContribution(
        txn,
        userId,
        goalId,
        movement.amount,
        movement.date,
      );
    }
    final rows = await txn.query(
      _goals,
      where: 'id = ? AND user_id = ?',
      whereArgs: [goalId, userId],
    );
    final goal = decodeGoal(userId, rows.single);
    final saved = _cents(await _sumFor(txn, userId, goalId));
    if (saved < 0 || saved > _cents(goal.targetAmount)) {
      throw AppException(
        'Los aportes de la meta "${goal.title}" no cuadran con su objetivo.',
      );
    }
    await _storeSaved(txn, userId, goalId, saved / 100);
  }

  /// Dinero apartado para metas en un mes (aportes menos retiros).
  Future<double> getMonthlyNetSavings(int userId, DateTime month) async {
    final db = await _helper.database;
    final range = monthDateRange(month);
    final rows = await db.query(
      _contributions,
      where: 'user_id = ? AND date >= ? AND date < ?',
      whereArgs: [userId, range.start, range.end],
    );
    return rows.fold<double>(
      0.0,
      (sum, row) => sum + decodeContribution(userId, row).amount,
    );
  }

  Future<void> _insertMovement(
    int userId,
    int goalId,
    double amount,
    DateTime date,
  ) async {
    final db = await _helper.database;
    await db.transaction((txn) async {
      await _insertContribution(txn, userId, goalId, amount, date);
      await _storeSaved(
        txn,
        userId,
        goalId,
        await _sumFor(txn, userId, goalId),
      );
    });
  }

  static Future<void> _insertContribution(
    DatabaseExecutor txn,
    int userId,
    int goalId,
    double amount,
    DateTime date,
  ) => txn.insert(_contributions, {
    'user_id': userId,
    'goal_id': goalId,
    'amount': 0,
    'data': DataVault.cipherFor(userId)
        .encryptJson({'amount': amount}, _contributions),
    'date': dateKey(date),
  });

  static Future<double> _sumFor(
    DatabaseExecutor txn,
    int userId,
    int goalId,
  ) async {
    final rows = await txn.query(
      _contributions,
      where: 'goal_id = ? AND user_id = ?',
      whereArgs: [goalId, userId],
    );
    return rows.fold<double>(
      0.0,
      (sum, row) => sum + decodeContribution(userId, row).amount,
    );
  }

  /// El ahorro de la meta se guarda redondeado a centavos y siempre igual a
  /// la suma del historial.
  static Future<void> _storeSaved(
    DatabaseExecutor txn,
    int userId,
    int goalId,
    double saved,
  ) async {
    final rows = await txn.query(
      _goals,
      where: 'id = ? AND user_id = ?',
      whereArgs: [goalId, userId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw const AppException('No se encontró esta meta de ahorro.');
    }
    final goal = decodeGoal(userId, rows.first);
    await txn.update(
      _goals,
      {
        'data': DataVault.cipherFor(userId).encryptJson(
          _goalData(goal.title, goal.targetAmount, _cents(saved) / 100),
          _goals,
        ),
      },
      where: 'id = ? AND user_id = ?',
      whereArgs: [goalId, userId],
    );
  }
}
