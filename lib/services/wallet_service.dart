import '../models/wallet.dart';
import 'expense_service.dart';
import 'income_service.dart';

/// Tipos de dinero que ha usado la cuenta.
class WalletService {
  /// Nombres usados, del más reciente al más antiguo.
  Future<List<String>> getUsed(int userId) async {
    final movements = [
      for (final i in await IncomeService().getIncomes(userId))
        (date: i.date, wallet: i.wallet),
      for (final e in await ExpenseService().getAllExpenses(userId))
        (date: e.date, wallet: e.wallet),
    ]..sort((a, b) => b.date.compareTo(a.date));
    return {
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
