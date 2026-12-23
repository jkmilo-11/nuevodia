import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:nuevodia/database/database_helper.dart';
import 'package:nuevodia/models/income.dart';
import 'package:nuevodia/services/auth_service.dart';
import 'package:nuevodia/services/balance_service.dart';
import 'package:nuevodia/services/data_export_service.dart';
import 'package:nuevodia/services/data_import_service.dart';
import 'package:nuevodia/services/expense_service.dart';
import 'package:nuevodia/services/income_service.dart';
import 'package:nuevodia/services/savings_goal_service.dart';
import 'package:nuevodia/utils/app_exception.dart';
import 'package:nuevodia/utils/csv.dart';
import 'package:nuevodia/utils/dates.dart';

import 'helpers/test_database.dart';

Future<int> _account(String email) =>
    AuthService().register(name: 'Ana', email: email, password: 'secreta123');

void main() {
  setUpAll(() => initializeDateFormatting('es'));
  setUp(() {
    AuthService.pbkdf2Iterations = 1000;
    return useInMemoryDatabase();
  });
  tearDown(DatabaseHelper.reset);

  final importer = DataImportService();

  /// Cuenta con un poco de todo.
  Future<int> filledAccount() async {
    final userId = await _account('ana@correo.com');
    await BalanceService().setOpeningBalance(userId, 80000);
    await IncomeService().saveIncome(
      userId: userId,
      date: DateTime(2026, 11, 3),
      amount: 1500.5,
      type: IncomeType.passive,
      description: 'Arriendo; local "A"',
      wallet: 'nequi ',
    );
    // Dos gastos idénticos el mismo día son dos gastos.
    for (var i = 0; i < 2; i++) {
      await ExpenseService().saveExpense(
        userId: userId,
        category: 'Alimentación',
        description: '=Café',
        amount: 4000,
        wallet: i == 0 ? 'Davivienda' : '',
        date: DateTime(2026, 12, 1),
      );
    }
    final goals = SavingsGoalService();
    final goalId = await goals.createGoal(
      userId: userId,
      title: 'Viaje',
      targetAmount: 1000,
      targetDate: DateTime(2030, 1, 31),
    );
    await goals.addSavings(
      userId: userId,
      goalId: goalId,
      amount: 900,
      date: DateTime(2026, 12, 2),
    );
    await goals.withdrawSavings(
      userId: userId,
      goalId: goalId,
      amount: 200,
      date: DateTime(2026, 12, 3),
    );
    return userId;
  }

  test('un respaldo se recupera completo en otra cuenta', () async {
    final source = await filledAccount();
    final csv = await DataExportService().buildCsv(source);
    final target = await _account('nueva@correo.com');

    final plan = await importer.read(target, '\uFEFF$csv');
    expect(plan.problems, isEmpty);
    expect(plan.duplicates, 0);
    expect((plan.incomes, plan.expenses, plan.goals), (1, 2, 1));
    expect(plan.goalMovements, 2);
    await importer.apply(target, plan);

    expect(await DataExportService().buildCsv(target), csv);
    expect(csv, contains('1500,50;Nequi'));
    final income = (await IncomeService().getIncomes(target)).single;
    expect(income.wallet, 'Nequi');
    final expenses = await ExpenseService().getAllExpenses(target);
    expect([for (final e in expenses) e.wallet], ['Davivienda', '']);
    final before = await BalanceService().getBalance(source);
    final after = await BalanceService().getBalance(target);
    expect(after.available, before.available);
    expect(after.available, 80000 + 1500.5 - 8000 - 700);
  });

  test('importar dos veces no repite nada', () async {
    final userId = await filledAccount();
    final csv = await DataExportService().buildCsv(userId);
    final plan = await importer.read(userId, csv);
    expect(plan.isEmpty, isTrue);
    expect(plan.problems, isEmpty);
  });

  test(
    'lee respaldos de la versión 1 y archivos guardados desde Excel',
    () async {
      final userId = await _account('ana@correo.com');
      final plan = await importer.read(
        userId,
        'Tipo,Fecha,Categoría o meta,Descripción,Monto\n'
        'Ingreso neto,2026-11,,Salario,"1.200.000"\n'
        'Gasto,05/11/2026,Salud,Medicinas,"42.000,50"\n',
      );
      expect(plan.problems, isEmpty);
      await importer.apply(userId, plan);
      final income = (await IncomeService().getIncomes(userId)).single;
      expect(income.date, DateTime(2026, 11, 1));
      expect(income.amount, 1200000);
      final expense = (await ExpenseService().getAllExpenses(userId)).single;
      expect(expense.date, DateTime(2026, 11, 5));
      expect(expense.amount, 42000.5);
    },
  );

  test('une los bancos escritos de distinta forma', () async {
    final userId = await _account('ana@correo.com');
    final plan = await importer.read(
      userId,
      'Tipo;Fecha;Categoría o meta;Descripción;Monto;Tipo de dinero\n'
      'Gasto;2026-12-01;Salud;Uno;10;Davivienda\n'
      'Gasto;2026-12-02;Salud;Dos;10; davivienda\n',
    );
    await importer.apply(userId, plan);
    final expenses = await ExpenseService().getAllExpenses(userId);
    expect({for (final e in expenses) e.wallet}, {'Davivienda'});
  });

  test('explica las filas que no entiende e importa las demás', () async {
    final userId = await _account('ana@correo.com');
    final plan = await importer.read(
      userId,
      'Tipo;Fecha;Categoría o meta;Descripción;Monto\r\n'
      'Gasto;2026-02-31;Salud;Medicinas;10\r\n'
      'Gasto;2026-12-01;Salud;Medicinas;diez\r\n'
      'Gasto;2999-01-01;Salud;Medicinas;10\r\n'
      'Otro;2026-12-01;;;10\r\n'
      'Aporte a meta;2026-12-01;Moto;;10\r\n'
      'Gasto;2026-12-01;Salud;Medicinas;10\r\n',
    );
    expect(plan.expenses, 1);
    expect(plan.problems, hasLength(5));
    expect(plan.problems.first, 'Fila 2: la fecha no es válida');
  });

  test('rechaza otros archivos y no guarda nada si algo falla', () async {
    final userId = await _account('ana@correo.com');
    await expectLater(
      importer.read(userId, 'fecha;valor\n2026-12-01;10'),
      throwsA(isA<AppException>()),
    );
    await expectLater(importer.read(userId, ''), throwsA(isA<AppException>()));

    final plan = await importer.read(
      userId,
      'Tipo;Fecha;Categoría o meta;Descripción;Monto\n'
      'Ingreso activo;2026-12-01;;Venta;10\n'
      'Meta de ahorro (objetivo);2030-01-01;Moto;;100\n'
      'Aporte a meta;2026-12-01;Moto;;500\n',
    );
    await expectLater(
      importer.apply(userId, plan),
      throwsA(isA<AppException>()),
    );
    expect(await IncomeService().getIncomes(userId), isEmpty);
    expect(await SavingsGoalService().getGoals(userId), isEmpty);
  });

  test('el saldo se acumula de un mes a otro', () async {
    final userId = await _account('ana@correo.com');
    final service = BalanceService();
    expect((await service.getBalance(userId)).hasFunds, isFalse);
    await IncomeService().saveIncome(
      userId: userId,
      date: DateTime(2026, 11, 30),
      amount: 1000,
    );
    await ExpenseService().saveExpense(
      userId: userId,
      category: 'Otros',
      description: 'Regalo',
      amount: 300,
      date: DateTime(2026, 12, 1),
    );
    final november = await service.getBalance(
      userId,
      before: DateTime(2026, 12),
    );
    expect(november.available, 1000);
    final total = await service.getBalance(userId);
    expect(total.available, 700);
    expect(total.hasFunds, isTrue);

    // El saldo inicial no borra el nombre, que está en el mismo perfil.
    await service.setOpeningBalance(userId, 50);
    expect((await service.getBalance(userId)).available, 750);
    expect((await AuthService().getUser(userId))!.name, 'Ana');
  });

  test('montos y fechas del CSV', () {
    expect(parseCsvAmount('1500,50'), 1500.5);
    expect(parseCsvAmount('1.500'), 1500);
    expect(parseCsvAmount('1,234,567.89'), 1234567.89);
    expect(parseCsvAmount(r'$ 1.500'), 1500);
    expect(parseCsvAmount('-50'), -50);
    expect(parseCsvAmount('1e9'), isNull);
    expect(parseCsvAmount(''), isNull);
    expect(parseCsvDate('2026-12'), DateTime(2026, 12));
    expect(parseCsvDate('1/2/2026'), DateTime(2026, 2, 1));
    expect(parseCsvDate('2026-13-01'), isNull);
    expect(parseCsv('a;b\n"x\ny";"c""d"'), [
      ['a', 'b'],
      ['x\ny', 'c"d'],
    ]);
  });

  test('los días del historial se nombran', () {
    final now = DateTime(2026, 12, 22, 9);
    expect(dayLabel(DateTime(2026, 12, 22), now: now), 'Hoy');
    expect(dayLabel(DateTime(2026, 12, 21), now: now), 'Ayer');
    expect(dayLabel(DateTime(2026, 12, 14), now: now), 'Lunes 14 de diciembre');
  });
}
