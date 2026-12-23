import 'package:flutter_test/flutter_test.dart';
import 'package:nuevodia/database/database_helper.dart';
import 'package:nuevodia/models/wallet.dart';
import 'package:nuevodia/services/auth_service.dart';
import 'package:nuevodia/services/expense_service.dart';
import 'package:nuevodia/services/income_service.dart';
import 'package:nuevodia/services/wallet_service.dart';

import 'helpers/test_database.dart';

void main() {
  setUp(() {
    AuthService.pbkdf2Iterations = 1000;
    return useInMemoryDatabase();
  });
  tearDown(DatabaseHelper.reset);

  test('unifica nombres y ordena los de la app primero', () {
    expect(Wallet.canonical(' nequi '), 'Nequi');
    expect(Wallet.canonical('davivienda', ['Davivienda']), 'Davivienda');
    expect(Wallet.sorted(['', 'Nu', 'Davivienda', 'Efectivo', 'Nu']), [
      'Efectivo',
      'Nu',
      'Davivienda',
      '',
    ]);
  });

  test('suma lo que entró y salió con cada tipo de dinero', () async {
    final userId = await AuthService().register(
      name: 'Ana',
      email: 'ana@correo.com',
      password: 'secreta123',
    );
    await IncomeService().saveIncome(
      userId: userId,
      date: DateTime(2026, 12, 1),
      amount: 900,
      wallet: 'Nequi',
    );
    Future<int> spend(DateTime date, double amount, String wallet) =>
        ExpenseService().saveExpense(
          userId: userId,
          category: 'Salud',
          description: 'Gasto',
          amount: amount,
          date: date,
          wallet: wallet,
        );
    await spend(DateTime(2026, 12, 2), 200, 'Nequi');
    final id = await spend(DateTime(2026, 12, 3), 50, '');
    // De otro mes: no suma, pero se ofrece al registrar.
    await spend(DateTime(2026, 11, 3), 70, 'Davivienda');

    final service = WalletService();
    var totals = await service.getMonthTotals(userId, DateTime(2026, 12));
    expect(
      [for (final t in totals) (t.wallet, t.income, t.spent)],
      [('Nequi', 900, 200), ('', 0, 50)],
    );
    expect(await service.getUsed(userId), ['Nequi', 'Davivienda']);
    WalletService.remember(userId, 'Davivienda');
    expect(await service.getUsed(userId), ['Davivienda', 'Nequi']);

    await ExpenseService().updateExpense(
      userId: userId,
      expenseId: id,
      category: 'Salud',
      description: 'Gasto',
      amount: 50,
      date: DateTime(2026, 12, 3),
      wallet: 'Efectivo',
    );
    totals = await service.getMonthTotals(userId, DateTime(2026, 12));
    expect([for (final t in totals) t.wallet], ['Efectivo', 'Nequi']);
  });
}
