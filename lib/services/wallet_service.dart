import '../models/wallet.dart';
import 'expense_service.dart';
import 'income_service.dart';

/// Tipos de dinero que ha usado la cuenta.
class WalletService {
  /// Último tipo de dinero que registró cada cuenta desde que se abrió la app.
  /// Los movimientos solo guardan el día: sin esto no se sabe cuál fue el
  /// último entre un ingreso y un gasto de hoy.
  static final Map<int, String> _last = {};

  static void remember(int userId, String wallet) {
    if (wallet.isNotEmpty) _last[userId] = wallet;
  }

  /// Nombres usados, del más reciente al más antiguo.
  Future<List<String>> getUsed(int userId) async {
    final movements =
        [
          for (final i in await IncomeService().getIncomes(userId))
            (date: i.date, id: i.id, wallet: i.wallet),
          for (final e in await ExpenseService().getAllExpenses(userId))
            (date: e.date, id: e.id, wallet: e.wallet),
        ]..sort((a, b) {
          final byDate = b.date.compareTo(a.date);
          return byDate != 0 ? byDate : b.id.compareTo(a.id);
        });
    return {
      ?_last[userId],
      for (final m in movements)
        if (m.wallet.isNotEmpty) m.wallet,
    }.toList();
  }

  /// Entradas y salidas de un mes por tipo de dinero.
  Future<List<WalletTotals>> getMonthTotals(int userId, DateTime month) async {
    final income = <String, double>{};
    for (final i in await IncomeService().getIncomes(userId, month: month)) {
      income[i.wallet] = (income[i.wallet] ?? 0) + i.amount;
    }
    final spent = <String, double>{};
    for (final e in await ExpenseService().getExpenses(userId, month)) {
      spent[e.wallet] = (spent[e.wallet] ?? 0) + e.amount;
    }
    return [
      for (final wallet in Wallet.sorted([...income.keys, ...spent.keys]))
        WalletTotals(
          wallet: wallet,
          income: income[wallet] ?? 0,
          spent: spent[wallet] ?? 0,
        ),
    ];
  }
}
