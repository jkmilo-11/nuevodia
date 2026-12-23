import '../database/database_helper.dart';
import '../models/income.dart';
import '../models/wallet.dart';
import '../utils/app_exception.dart';
import '../utils/csv.dart';
import '../utils/dates.dart';
import '../utils/error_message.dart';
import '../utils/text.dart';
import 'balance_service.dart';
import 'data_export_service.dart';
import 'expense_service.dart';
import 'income_service.dart';
import 'savings_goal_service.dart';
import 'wallet_service.dart';

/// Lo que se agregaría al importar un respaldo, para mostrarlo antes de
/// guardar.
class ImportPlan {
  double? _opening;
  final List<
    ({
      IncomeType type,
      DateTime date,
      String description,
      double amount,
      String wallet,
    })
  >
  _incomes = [];
  final List<
    ({
      String category,
      DateTime date,
      String description,
      double amount,
      String wallet,
    })
  >
  _expenses = [];
  final List<_GoalPlan> _goals = [];

  /// Filas que ya estaban en la cuenta y no se repiten.
  int duplicates = 0;

  /// Filas que no se pudieron leer, con su número y el motivo.
  final List<String> problems = [];

  bool get hasOpening => _opening != null;
  int get incomes => _incomes.length;
  int get expenses => _expenses.length;
  int get goals => _goals.where((g) => g.existingId == null).length;
  int get goalMovements =>
      _goals.fold(0, (sum, goal) => sum + goal.movements.length);

  bool get isEmpty =>
      !hasOpening &&
      incomes == 0 &&
      expenses == 0 &&
      goals == 0 &&
      goalMovements == 0;
}

class _GoalPlan {
  _GoalPlan({
    this.existingId,
    required this.title,
    required this.target,
    required this.date,
    required this.existing,
  });

  final int? existingId;
  final String title;
  final double target;
  final DateTime date;

  /// Movimientos que la meta ya tenía.
  final _Counter existing;
  final List<({double amount, DateTime date})> movements = [];
}

/// Cuenta elementos iguales: dos cafés idénticos el mismo día son dos
/// gastos, no un repetido.
class _Counter {
  final Map<String, int> _counts = {};

  void add(String key) => _counts[key] = (_counts[key] ?? 0) + 1;

  /// Descuenta uno si queda; `false` si no hay.
  bool take(String key) {
    final count = _counts[key] ?? 0;
    if (count == 0) return false;
    _counts[key] = count - 1;
    return true;
  }
}

/// Carga un respaldo CSV hecho con [DataExportService]. Agrega lo que falta
/// y nunca borra ni cambia lo que ya está en la cuenta.
class DataImportService {
  /// Un respaldo de muchos años cabe de sobra.
  static const int maxBytes = 5 * 1024 * 1024;

  /// Identifica un movimiento. No incluye el tipo de dinero: un respaldo
  /// anterior a la 2.2 no lo trae y duplicaría lo que ya está.
  static String _key(DateTime date, String a, String b, double amount) =>
      '${dateKey(date)}|${normalizeText(a)}|${b.trim()}|'
      '${(amount * 100).round()}';

  /// Quita la comilla que el respaldo antepone a los textos que Excel
  /// tomaría por fórmulas.
  static String _text(String value) =>
      value.length > 1 && value[0] == "'" && '=+-@\t\r'.contains(value[1])
      ? value.substring(1)
      : value;

  /// Lee el archivo y lo compara con la cuenta, sin guardar nada.
  Future<ImportPlan> read(int userId, String csv) async {
    final rows = parseCsv(csv);
    final header = rows.isEmpty
        ? const <String>[]
        : [for (final cell in rows.first) normalizeText(cell)];
    final expected = [
      for (final name in BackupRow.header.take(BackupRow.requiredColumns))
        normalizeText(name),
    ];
    if (header.length < expected.length ||
        [for (var i = 0; i < expected.length; i++) header[i] == expected[i]]
            .contains(false)) {
      throw const AppException(
        'Este archivo no es un respaldo de NuevoDia. Elige el CSV que '
        'enviaste desde "Enviar respaldo".',
      );
    }

    final walletColumn = header.indexOf(normalizeText(BackupRow.header.last));

    final plan = ImportPlan();
    final knownIncomes = _Counter();
    for (final i in await IncomeService().getIncomes(userId)) {
      knownIncomes.add(_key(i.date, i.type.name, i.description, i.amount));
    }
    final knownExpenses = _Counter();
    for (final e in await ExpenseService().getAllExpenses(userId)) {
      knownExpenses.add(_key(e.date, e.category, e.description, e.amount));
    }
    final wallets = await WalletService().getUsed(userId);
    final goalService = SavingsGoalService();
    final knownGoals = await goalService.getGoals(userId);
    final opening = await BalanceService().getOpeningBalance(userId);
    final currentGoal = <String, _GoalPlan>{};

    for (var i = 1; i < rows.length; i++) {
      final row = rows[i];
      if (row.every((cell) => cell.trim().isEmpty)) continue;
      try {
        if (row.length < expected.length) {
          throw const AppException('faltan columnas');
        }
        final type = normalizeText(row[0]);
        final group = _text(row[2]).trim();
        final description = _text(row[3]).trim();
        final wallet = walletColumn >= 0 && walletColumn < row.length
            ? Wallet.canonical(_text(row[walletColumn]), wallets)
            : '';
        // Para que el siguiente "davivienda" se una a este "Davivienda".
        if (wallet.isNotEmpty) wallets.add(wallet);
        final amount = parseCsvAmount(row[4]);
        if (amount == null) throw const AppException('el monto no es válido');

        if (type == normalizeText(BackupRow.opening)) {
          if (amount < 0) throw const AppException('el monto no es válido');
          if (opening > 0 || plan.hasOpening) {
            plan.duplicates++;
          } else if (amount > 0) {
            plan._opening = amount;
          }
          continue;
        }

        final date = parseCsvDate(row[1]);
        if (date == null) throw const AppException('la fecha no es válida');

        if (type == normalizeText(BackupRow.activeIncome) ||
            type == normalizeText(BackupRow.passiveIncome) ||
            type == normalizeText(BackupRow.legacyIncome)) {
          final incomeType = type == normalizeText(BackupRow.passiveIncome)
              ? IncomeType.passive
              : IncomeType.active;
          IncomeService.validate(description, amount, date, wallet);
          if (knownIncomes.take(
            _key(date, incomeType.name, description, amount),
          )) {
            plan.duplicates++;
          } else {
            plan._incomes.add((
              type: incomeType,
              date: date,
              description: description,
              amount: amount,
              wallet: wallet,
            ));
          }
        } else if (type == normalizeText(BackupRow.expense)) {
          ExpenseService.validate(group, description, amount, date, wallet);
          if (knownExpenses.take(_key(date, group, description, amount))) {
            plan.duplicates++;
          } else {
            plan._expenses.add((
              category: group,
              date: date,
              description: description,
              amount: amount,
              wallet: wallet,
            ));
          }
        } else if (type == normalizeText(BackupRow.goal)) {
          SavingsGoalService.validateGoal(group, amount);
          final index = knownGoals.indexWhere((g) => g.title == group);
          final known = index < 0 ? null : knownGoals.removeAt(index);
          final movements = _Counter();
          if (known != null) {
            plan.duplicates++;
            for (final c in await goalService.getContributions(
              userId,
              known.id,
            )) {
              movements.add(_key(c.date, '', '', c.amount));
            }
          }
          final goal = _GoalPlan(
            existingId: known?.id,
            title: group,
            target: amount,
            date: date,
            existing: movements,
          );
          plan._goals.add(goal);
          currentGoal[group] = goal;
        } else if (type == normalizeText(BackupRow.deposit) ||
            type == normalizeText(BackupRow.withdrawal)) {
          final goal = currentGoal[group];
          if (goal == null) {
            throw AppException('no está la meta "$group" en el archivo');
          }
          final isDeposit = type == normalizeText(BackupRow.deposit);
          if (amount == 0 || isDeposit != amount > 0) {
            throw const AppException('el monto no es válido');
          }
          if (isFutureDay(date)) {
            throw const AppException('la fecha no puede ser futura');
          }
          if (goal.existing.take(_key(date, '', '', amount))) {
            plan.duplicates++;
          } else {
            goal.movements.add((amount: amount, date: date));
          }
        } else {
          throw AppException('no se reconoce el tipo "${row[0]}"');
        }
      } catch (e) {
        plan.problems.add('Fila ${i + 1}: ${friendlyError(e)}');
      }
    }
    return plan;
  }

  /// Guarda todo lo de [plan], o nada si algo falla.
  Future<void> apply(int userId, ImportPlan plan) async {
    final db = await DatabaseHelper.instance.database;
    final goalService = SavingsGoalService();
    await db.transaction((txn) async {
      for (final income in plan._incomes) {
        await IncomeService().saveIncome(
          userId: userId,
          date: income.date,
          amount: income.amount,
          type: income.type,
          description: income.description,
          wallet: income.wallet,
          txn: txn,
        );
      }
      for (final expense in plan._expenses) {
        await ExpenseService().saveExpense(
          userId: userId,
          category: expense.category,
          description: expense.description,
          wallet: expense.wallet,
          amount: expense.amount,
          date: expense.date,
          txn: txn,
        );
      }
      for (final goal in plan._goals) {
        final goalId =
            goal.existingId ??
            await goalService.createGoal(
              userId: userId,
              title: goal.title,
              targetAmount: goal.target,
              targetDate: goal.date,
              txn: txn,
            );
        if (goal.movements.isEmpty) continue;
        await goalService.importContributions(
          txn,
          userId: userId,
          goalId: goalId,
          movements: goal.movements,
        );
      }
      final opening = plan._opening;
      if (opening != null) {
        await BalanceService().setOpeningBalance(userId, opening, txn: txn);
      }
    });
  }
}
