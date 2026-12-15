import 'dart:io';

import 'package:crypto/crypto.dart';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:nuevodia/database/database_helper.dart';
import 'package:nuevodia/services/auth_service.dart';
import 'package:nuevodia/services/data_export_service.dart';
import 'package:nuevodia/services/expense_service.dart';
import 'package:nuevodia/services/income_service.dart';
import 'package:nuevodia/services/savings_goal_service.dart';
import 'package:nuevodia/services/summary_service.dart';

import 'helpers/test_database.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));
  setUp(() {
    AuthService.resetAttempts();
    return useInMemoryDatabase();
  });
  tearDown(DatabaseHelper.reset);

  group('AuthService', () {
    final auth = AuthService();

    test('registra e inicia sesión sin exponer el hash', () async {
      await auth.register(
        name: 'Ana',
        email: ' Ana@Correo.com ',
        password: 'secreta123',
      );

      final user = await auth.login(
        email: 'ana@correo.com',
        password: 'secreta123',
      );

      expect(user, isNotNull);
      expect(user!.name, 'Ana');
      expect(user.email, 'ana@correo.com');

      final db = await DatabaseHelper.instance.database;
      final row = (await db.query('users')).single;
      expect(row['password_hash'] as String, startsWith('pbkdf2-sha256\$'));
    });

    test('rechaza una contraseña incorrecta', () async {
      await auth.register(
        name: 'Ana',
        email: 'ana@correo.com',
        password: 'secreta123',
      );

      expect(
        await auth.login(email: 'ana@correo.com', password: 'otra12345'),
        isNull,
      );
    });

    test('acepta y migra contraseñas con el hash antiguo', () async {
      final db = await DatabaseHelper.instance.database;
      const salt = 'c2FsdC1hbnRpZ3Vh';
      await db.insert('users', {
        'name': 'Luis',
        'email': 'luis@correo.com',
        'password_hash': sha256
            .convert(utf8.encode('$salt:clave-antigua'))
            .toString(),
        'salt': salt,
        'created_at': DateTime(2025).toIso8601String(),
      });

      final user = await auth.login(
        email: 'luis@correo.com',
        password: 'clave-antigua',
      );
      expect(user, isNotNull);

      final row = (await db.query('users')).single;
      expect(row['password_hash'] as String, startsWith('pbkdf2-sha256\$'));

      // Sigue funcionando después de la migración.
      expect(
        await auth.login(email: 'luis@correo.com', password: 'clave-antigua'),
        isNotNull,
      );
    });

    test('exige contraseñas de al menos 8 caracteres con letras y números', () {
      expect(AuthService.passwordProblem('abc1'), isNotNull);
      expect(AuthService.passwordProblem('soloLetras'), isNotNull);
      expect(AuthService.passwordProblem('12345678'), isNotNull);
      expect(AuthService.passwordProblem('password1'), isNotNull);
      expect(AuthService.passwordProblem('nuevodia2026'), isNull);
    });

    test('bloquea temporalmente tras 5 intentos fallidos', () async {
      var now = DateTime(2026, 12, 15, 10);
      final clocked = AuthService(clock: () => now);
      await clocked.register(
        name: 'Ana',
        email: 'ana@correo.com',
        password: 'secreta123',
      );
      for (var i = 0; i < AuthService.maxFailedAttempts; i++) {
        expect(
          await clocked.login(email: 'ana@correo.com', password: 'mala12345'),
          isNull,
        );
      }
      // Bloqueado incluso con la contraseña correcta.
      await expectLater(
        clocked.login(email: 'ana@correo.com', password: 'secreta123'),
        throwsA(isA<TooManyAttemptsException>()),
      );
      now = now.add(const Duration(seconds: 31));
      expect(
        await clocked.login(email: 'ana@correo.com', password: 'secreta123'),
        isNotNull,
      );
    });

    test('cambia la contraseña solo con la actual correcta', () async {
      final userId = await auth.register(
        name: 'Ana',
        email: 'ana@correo.com',
        password: 'secreta123',
      );
      await expectLater(
        auth.changePassword(
          userId: userId,
          currentPassword: 'otra12345',
          newPassword: 'nueva12345',
        ),
        throwsException,
      );
      await auth.changePassword(
        userId: userId,
        currentPassword: 'secreta123',
        newPassword: 'nueva12345',
      );
      expect(
        await auth.login(email: 'ana@correo.com', password: 'nueva12345'),
        isNotNull,
      );
    });
  });

  group('Cuenta y respaldo', () {
    test('borrar la cuenta elimina todos sus datos', () async {
      final auth = AuthService();
      final userId = await auth.register(
        name: 'Ana',
        email: 'ana@correo.com',
        password: 'secreta123',
      );
      await IncomeService().saveIncome(
        userId: userId,
        month: '2026-12',
        grossIncome: 1000,
        deductions: 0,
      );

      await expectLater(
        auth.deleteAccount(userId: userId, password: 'otra-clave'),
        throwsException,
      );
      await auth.deleteAccount(userId: userId, password: 'secreta123');

      final db = await DatabaseHelper.instance.database;
      expect(await db.query('users'), isEmpty);
      expect(await db.query('monthly_income'), isEmpty);
    });

    test('el respaldo CSV usa ; y coma decimal', () async {
      final userId = await _createUser();
      await IncomeService().saveIncome(
        userId: userId,
        month: '2026-12',
        grossIncome: 1500.5,
        deductions: 0,
        description: 'Salario; diciembre',
      );

      final csv = await DataExportService().buildCsv(userId);
      final lines = csv.split('\r\n');
      expect(lines.first, 'Tipo;Fecha;Categoría o meta;Descripción;Monto');
      expect(lines[1], 'Ingreso neto;2026-12;;"Salario; diciembre";1500,50');
    });

    test('el respaldo incluye los aportes y retiros de cada meta', () async {
      final userId = await _createUser();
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
        amount: 300,
        date: DateTime(2026, 12, 1),
      );
      await goals.withdrawSavings(
        userId: userId,
        goalId: goalId,
        amount: 50,
        date: DateTime(2026, 12, 2),
      );

      final lines = (await DataExportService().buildCsv(userId)).split('\r\n');
      expect(lines.sublist(1), [
        'Meta de ahorro (objetivo);2030-01-31;Viaje;;1000',
        'Aporte a meta;2026-12-01;Viaje;;300',
        'Retiro de meta;2026-12-02;Viaje;;-50',
      ]);
    });
  });

  group('SavingsGoalService', () {
    final service = SavingsGoalService();

    test('permite completar una meta con decimales exactos', () async {
      final userId = await _createUser();
      final goalId = await service.createGoal(
        userId: userId,
        title: 'Meta',
        targetAmount: 0.3,
        targetDate: DateTime(2030),
      );

      await service.addSavings(userId: userId, goalId: goalId, amount: 0.1);
      await service.addSavings(userId: userId, goalId: goalId, amount: 0.2);

      final goal = (await service.getGoals(userId)).single;
      expect(goal.savedAmount, 0.3);
      expect(goal.isCompleted, isTrue);
    });

    test('rechaza aportes que superan la meta', () async {
      final userId = await _createUser();
      final goalId = await service.createGoal(
        userId: userId,
        title: 'Meta',
        targetAmount: 100,
        targetDate: DateTime(2030),
      );

      expect(
        () => service.addSavings(userId: userId, goalId: goalId, amount: 101),
        throwsArgumentError,
      );
    });

    test('registra aportes y retiros con su historial', () async {
      final userId = await _createUser();
      final goalId = await service.createGoal(
        userId: userId,
        title: 'Viaje',
        targetAmount: 1000,
        targetDate: DateTime(2030),
      );
      await service.addSavings(
        userId: userId,
        goalId: goalId,
        amount: 600,
        date: DateTime(2026, 12, 3),
      );
      await service.withdrawSavings(
        userId: userId,
        goalId: goalId,
        amount: 100,
        date: DateTime(2026, 12, 10),
      );

      expect((await service.getGoal(userId, goalId)).savedAmount, 500);
      final history = await service.getContributions(userId, goalId);
      expect(history.map((c) => c.amount), [-100, 600]);
      expect(
        await service.getMonthlyNetSavings(userId, DateTime(2026, 12)),
        500,
      );
      expect(
        () => service.withdrawSavings(
          userId: userId,
          goalId: goalId,
          amount: 501,
        ),
        throwsArgumentError,
      );

      // No se puede borrar el aporte si el retiro dejaría saldo negativo.
      final deposit = history.firstWhere((c) => !c.isWithdrawal);
      await expectLater(
        service.deleteContribution(userId: userId, contributionId: deposit.id),
        throwsArgumentError,
      );
      final withdrawal = history.firstWhere((c) => c.isWithdrawal);
      await service.deleteContribution(
        userId: userId,
        contributionId: withdrawal.id,
      );
      expect((await service.getGoal(userId, goalId)).savedAmount, 600);
    });

    test('no deja bajar el objetivo por debajo de lo ahorrado', () async {
      final userId = await _createUser();
      final goalId = await service.createGoal(
        userId: userId,
        title: 'Meta',
        targetAmount: 1000,
        targetDate: DateTime(2030),
      );
      await service.addSavings(userId: userId, goalId: goalId, amount: 800);
      expect(
        () => service.updateGoal(
          userId: userId,
          goalId: goalId,
          title: 'Meta',
          targetAmount: 500,
          targetDate: DateTime(2030),
        ),
        throwsArgumentError,
      );
    });
  });

  group('ExpenseService', () {
    test('rechaza gastos con fecha futura y filtra por mes', () async {
      final userId = await _createUser();
      final service = ExpenseService();
      expect(
        () => service.saveExpense(
          userId: userId,
          category: 'Otros',
          description: 'Futuro',
          amount: 10,
          date: DateTime.now().add(const Duration(days: 3)),
        ),
        throwsArgumentError,
      );
      await service.saveExpense(
        userId: userId,
        category: 'Transporte',
        description: 'Bus',
        amount: 3000,
        date: DateTime(2026, 11, 30),
      );
      await service.saveExpense(
        userId: userId,
        category: 'Alimentación',
        description: 'Mercado',
        amount: 200000,
        date: DateTime(2026, 12, 1),
      );
      final december = await service.getExpenses(userId, DateTime(2026, 12));
      expect(december.map((e) => e.description), ['Mercado']);
      expect(await service.getMonthlyTotal(userId, DateTime(2026, 11)), 3000);
    });
  });

  group('SummaryService', () {
    test('el disponible descuenta gastos y ahorro del mes', () async {
      final userId = await _createUser();
      await IncomeService().saveIncome(
        userId: userId,
        month: '2026-12',
        grossIncome: 1000000,
        deductions: 0,
      );
      await ExpenseService().saveExpense(
        userId: userId,
        category: 'Vivienda',
        description: 'Arriendo',
        amount: 400000,
        date: DateTime(2026, 12, 5),
      );
      await ExpenseService().saveExpense(
        userId: userId,
        category: 'Entretenimiento',
        description: 'Cine',
        amount: 350000,
        date: DateTime(2026, 12, 6),
      );
      final goals = SavingsGoalService();
      final goalId = await goals.createGoal(
        userId: userId,
        title: 'Emergencias',
        targetAmount: 500000,
        targetDate: DateTime(2030),
      );
      await goals.addSavings(
        userId: userId,
        goalId: goalId,
        amount: 100000,
        date: DateTime(2026, 12, 7),
      );

      final summary = await SummaryService().getMonthlySummary(
        userId,
        DateTime(2026, 12),
      );
      expect(summary.netIncome, 1000000);
      expect(summary.totalExpenses, 750000);
      expect(summary.netSavings, 100000);
      expect(summary.availableMoney, 150000);
      expect(summary.needsExpenses, 400000);
      expect(summary.wantsExpenses, 350000);
      expect(summary.suggestedSavings, 100000);

      final tips = SummaryService().recommendations(summary);
      expect(tips.any((t) => t.contains('Tus deseos')), isTrue);
    });
  });

  group('IncomeService', () {
    final service = IncomeService();

    test('guarda varios ingresos en el mismo mes sin borrar ninguno', () async {
      final userId = await _createUser();
      await service.saveIncome(
        userId: userId,
        month: '2026-12',
        grossIncome: 4500000,
        deductions: 450000,
        description: 'Salario',
      );
      await service.saveIncome(
        userId: userId,
        month: '2026-12',
        grossIncome: 100,
        deductions: 0,
      );

      final incomes = await service.getIncomes(userId);
      expect(incomes, hasLength(2));
      expect(await service.getMonthNetTotal(userId, '2026-12'), 4050100);
    });
  });

  group('DatabaseHelper', () {
    test('migra una base de la versión 1 sin perder ingresos', () async {
      final factory = databaseFactory;
      final dir = await Directory.systemTemp.createTemp('nuevodia_test');
      final path = '${dir.path}/migracion.db';
      // Base "antigua" con el esquema de la versión 1 y un ingreso.
      final old = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          singleInstance: false,
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE users (id INTEGER PRIMARY KEY AUTOINCREMENT, '
              'name TEXT NOT NULL, email TEXT NOT NULL UNIQUE, '
              'password_hash TEXT NOT NULL, salt TEXT NOT NULL, '
              'created_at TEXT NOT NULL)',
            );
            await db.execute(
              'CREATE TABLE monthly_income (id INTEGER PRIMARY KEY '
              'AUTOINCREMENT, user_id INTEGER NOT NULL, month TEXT NOT NULL, '
              'gross_income REAL NOT NULL, deductions REAL NOT NULL, '
              'net_income REAL NOT NULL, UNIQUE(user_id, month))',
            );
            await db.execute(
              'CREATE TABLE movements (id INTEGER PRIMARY KEY AUTOINCREMENT, '
              'user_id INTEGER NOT NULL, type TEXT NOT NULL, '
              'category TEXT NOT NULL, description TEXT, amount REAL NOT NULL, '
              'date TEXT NOT NULL)',
            );
            await db.execute(
              'CREATE TABLE savings_goals (id INTEGER PRIMARY KEY '
              'AUTOINCREMENT, user_id INTEGER NOT NULL, title TEXT NOT NULL, '
              'target_amount REAL NOT NULL, saved_amount REAL NOT NULL '
              'DEFAULT 0, target_date TEXT NOT NULL, created_at TEXT NOT NULL)',
            );
            await db.insert('users', {
              'name': 'Ana',
              'email': 'ana@correo.com',
              'password_hash': 'x',
              'salt': 'x',
              'created_at': '2026-01-01',
            });
            await db.insert('savings_goals', {
              'user_id': 1,
              'title': 'Viaje',
              'target_amount': 1000,
              'saved_amount': 250,
              'target_date': '2030-01-01',
              'created_at': '2026-03-04T10:00:00.000',
            });
            await db.insert('monthly_income', {
              'user_id': 1,
              'month': '2026-11',
              'gross_income': 1000,
              'deductions': 100,
              'net_income': 900,
            });
          },
        ),
      );

      // La app abre la misma base (singleInstance) y la actualiza.
      DatabaseHelper.databasePath = path;
      final db = await DatabaseHelper.instance.database;
      expect(await db.getVersion(), DatabaseHelper.schemaVersion);

      final service = IncomeService();
      expect(await service.getMonthNetTotal(1, '2026-11'), 900);
      await service.saveIncome(
        userId: 1,
        month: '2026-11',
        grossIncome: 500,
        deductions: 0,
      );
      expect(await service.getMonthNetTotal(1, '2026-11'), 1400);

      // Lo ahorrado antes de la migración queda como un aporte.
      final history = await SavingsGoalService().getContributions(1, 1);
      expect(history.single.amount, 250);
      expect(history.single.date, DateTime(2026, 3, 4));
      await old.close();
      await DatabaseHelper.reset();
      await dir.delete(recursive: true);
    });
  });
}

Future<int> _createUser() async {
  final db = await DatabaseHelper.instance.database;
  return db.insert('users', {
    'name': 'Prueba',
    'email': 'prueba${DateTime.now().microsecondsSinceEpoch}@correo.com',
    'password_hash': 'x',
    'salt': 'x',
    'created_at': DateTime.now().toIso8601String(),
  });
}
