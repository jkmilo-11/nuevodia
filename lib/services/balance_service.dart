import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';
import '../models/balance.dart';
import '../utils/app_exception.dart';
import 'crypto/data_vault.dart';
import 'expense_service.dart';
import 'income_service.dart';
import 'savings_goal_service.dart';

/// Saldo disponible y saldo inicial de la cuenta.
class BalanceService {
  final DatabaseHelper _helper = DatabaseHelper.instance;

  static const String _openingKey = 'opening_balance';

  /// Saldo con los movimientos anteriores a [before] (sin él, con todos).
  Future<Balance> getBalance(int userId, {DateTime? before}) async {
    bool counts(DateTime date) => before == null || date.isBefore(before);

    final incomes = await IncomeService().getIncomes(userId);
    final expenses = await ExpenseService().getAllExpenses(userId);
    final savings = await SavingsGoalService().getAllContributions(userId);
    return Balance(
      opening: await getOpeningBalance(userId),
      income: incomes
          .where((i) => counts(i.date))
          .fold(0.0, (sum, i) => sum + i.amount),
      expenses: expenses
          .where((e) => counts(e.date))
          .fold(0.0, (sum, e) => sum + e.amount),
      savings: savings
          .where((c) => counts(c.date))
          .fold(0.0, (sum, c) => sum + c.amount),
    );
  }

  Future<Map<String, Object?>> _profile(
    int userId, [
    DatabaseExecutor? txn,
  ]) async {
    final db = txn ?? await _helper.database;
    final rows = await db.query(
      'users',
      columns: ['profile'],
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) throw const AppException('No se encontró tu cuenta.');
    final profile = rows.first['profile'];
    if (profile == null) return {};
    return DataVault.cipherFor(userId).decryptJson(profile, 'users');
  }

  Future<double> getOpeningBalance(int userId) async =>
      ((await _profile(userId))[_openingKey] as num?)?.toDouble() ?? 0;

  /// Se guarda cifrado, junto al nombre, en el perfil de la cuenta.
  Future<void> setOpeningBalance(
    int userId,
    double amount, {
    DatabaseExecutor? txn,
  }) async {
    if (amount < 0 || !amount.isFinite) {
      throw ArgumentError('El saldo inicial no puede ser negativo.');
    }
    final profile = {...await _profile(userId, txn), _openingKey: amount};
    final db = txn ?? await _helper.database;
    await db.update(
      'users',
      {'profile': DataVault.cipherFor(userId).encryptJson(profile, 'users')},
      where: 'id = ?',
      whereArgs: [userId],
    );
  }
}
