import 'dart:io';

import 'package:crypto/crypto.dart';

import 'dart:convert';

import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:nuevodia/database/database_helper.dart';
import 'package:nuevodia/models/income.dart';
import 'package:nuevodia/services/auth_service.dart';
import 'package:nuevodia/services/crypto/data_cipher.dart';
import 'package:nuevodia/services/crypto/data_vault.dart';
import 'package:nuevodia/services/session_service.dart';
import 'package:nuevodia/utils/app_exception.dart';
import 'package:nuevodia/utils/error_message.dart';
import 'package:nuevodia/services/data_export_service.dart';
import 'package:nuevodia/services/expense_service.dart';
import 'package:nuevodia/services/income_service.dart';
import 'package:nuevodia/services/savings_goal_service.dart';
import 'package:nuevodia/services/summary_service.dart';

import 'helpers/test_database.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));
  setUp(() {
    // Pocas iteraciones para que las pruebas no tarden; la app usa 600.000.
    AuthService.pbkdf2Iterations = 1000;
    DataVault.lockAll();
    FlutterSecureStorage.setMockInitialValues({});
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
      expect(row['password_hash'] as String, startsWith('nd2\$1000\$'));
      // El nombre se guarda cifrado y la clave de datos, envuelta.
      expect(row['name'], '');
      expect(row['profile'], isA<Uint8List>());
      expect(row['data_key'], isA<Uint8List>());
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
      expect(row['password_hash'] as String, startsWith('nd2\$'));
      expect(user!.name, 'Luis');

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

    test('los intentos fallidos no se reinician con otra instancia '
        '(equivale a recargar la página)', () async {
      final now = DateTime(2026, 12, 15, 10);
      await AuthService(
        clock: () => now,
      ).register(name: 'Ana', email: 'ana@correo.com', password: 'secreta123');
      for (var i = 0; i < AuthService.maxFailedAttempts; i++) {
        await AuthService(clock: () => now)
            .login(email: 'ana@correo.com', password: 'mala12345');
      }
      await expectLater(
        AuthService(clock: () => now)
            .login(email: 'ana@correo.com', password: 'secreta123'),
        throwsA(isA<TooManyAttemptsException>()),
      );
    });

    test('vuelve a guardar el hash si las iteraciones son menos que las '
        'actuales, sin perder los datos', () async {
      final userId = await auth.register(
        name: 'Ana',
        email: 'ana@correo.com',
        password: 'secreta123',
      );
      await IncomeService().saveIncome(
        userId: userId,
        date: DateTime(2026, 12),
        amount: 1000,
      );
      DataVault.lockAll();
      AuthService.pbkdf2Iterations = 2000;

      expect(
        await auth.login(email: 'ana@correo.com', password: 'secreta123'),
        isNotNull,
      );
      final db = await DatabaseHelper.instance.database;
      expect(
        (await db.query('users')).single['password_hash'] as String,
        startsWith('nd2\$2000\$'),
      );
      expect(await _incomeTotal(userId, DateTime(2026, 12)), 1000);
    });

    test(
      'migra el formato PBKDF2 anterior y cifra los datos en claro',
      () async {
        final db = await DatabaseHelper.instance.database;
        const salt = 'c2FsdA==';
        final hash = (await pbkdf2ForTest('clave2026', salt, 1000));
        final userId = await db.insert('users', {
          'name': 'Ana',
          'email': 'ana@correo.com',
          'password_hash': 'pbkdf2-sha256\$1000\$$hash',
          'salt': salt,
          'created_at': '2026-12-01',
        });
        await db.insert('movements', {
          'user_id': userId,
          'type': 'expense',
          'category': 'Salud',
          'description': 'Medicinas',
          'amount': 42000,
          'date': '2026-12-02',
        });

        expect(
          await auth.login(email: 'ana@correo.com', password: 'clave2026'),
          isNotNull,
        );
        final row = (await db.query('movements')).single;
        expect(row['description'], isNull);
        expect(row['amount'], 0);
        expect(row['data'], isA<Uint8List>());
        final expenses = await ExpenseService().getExpenses(
          userId,
          DateTime(2026, 12),
        );
        expect(expenses.single.description, 'Medicinas');
        expect(expenses.single.amount, 42000);
      },
    );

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
        date: DateTime(2026, 12),
        amount: 1000,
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
        date: DateTime(2026, 12),
        amount: 1500.5,
        description: 'Salario; diciembre',
      );

      final csv = await DataExportService().buildCsv(userId);
      final lines = csv.split('\r\n');
      expect(
        lines.first,
        'Tipo;Fecha;Categoría o meta;Descripción;Monto;Tipo de dinero',
      );
      expect(
        lines[1],
        'Ingreso activo;2026-12-01;;"Salario; diciembre";1500,50;',
      );
    });

    test(
      'el respaldo neutraliza textos que Excel tomaría por fórmulas',
      () async {
        final userId = await _createUser();
        await ExpenseService().saveExpense(
          userId: userId,
          category: 'Otros',
          description: '=HYPERLINK("http://x";"clic")',
          amount: 10,
          date: DateTime(2026, 12, 1),
        );
        final lines = (await DataExportService().buildCsv(userId))
            .split('\r\n');
        expect(
          lines[1],
          'Gasto;2026-12-01;Otros;"\'=HYPERLINK(""http://x"";""clic"")";10;',
        );
      },
    );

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
        'Meta de ahorro (objetivo);2030-01-31;Viaje;;1000;',
        'Aporte a meta;2026-12-01;Viaje;;300;',
        'Retiro de meta;2026-12-02;Viaje;;-50;',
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
      final november = await service.getExpenses(userId, DateTime(2026, 11));
      expect(november.single.amount, 3000);
    });
  });

  group('SummaryService', () {
    test('el disponible descuenta gastos y ahorro del mes', () async {
      final userId = await _createUser();
      await IncomeService().saveIncome(
        userId: userId,
        date: DateTime(2026, 12),
        amount: 1000000,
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
      expect(summary.totalIncome, 1000000);
      expect(summary.totalExpenses, 750000);
      expect(summary.netSavings, 100000);
      expect(summary.monthResult, 150000);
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
        date: DateTime(2026, 12),
        amount: 4050000,
        description: 'Salario',
      );
      await service.saveIncome(
        userId: userId,
        date: DateTime(2026, 12),
        amount: 100,
      );

      final incomes = await service.getIncomes(userId);
      expect(incomes, hasLength(2));
      expect(await _incomeTotal(userId, DateTime(2026, 12)), 4050100);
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
              'password_hash': sha256
                  .convert(utf8.encode('x:clave-antigua'))
                  .toString(),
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

      // Los datos antiguos se cifran al iniciar sesión.
      final user = await AuthService().login(
        email: 'ana@correo.com',
        password: 'clave-antigua',
      );
      expect(user!.name, 'Ana');
      final service = IncomeService();
      expect(await _incomeTotal(1, DateTime(2026, 11)), 900);
      final migrated = (await service.getIncomes(1)).single;
      expect(migrated.date, DateTime(2026, 11, 1));
      expect(migrated.type, IncomeType.active);
      await service.saveIncome(
        userId: 1,
        date: DateTime(2026, 11),
        amount: 500,
      );
      expect(await _incomeTotal(1, DateTime(2026, 11)), 1400);

      // Lo ahorrado antes de la migración queda como un aporte.
      final history = await SavingsGoalService().getContributions(1, 1);
      expect(history.single.amount, 250);
      expect(history.single.date, DateTime(2026, 3, 4));
      expect((await SavingsGoalService().getGoal(1, 1)).title, 'Viaje');
      final raw = (await db.query('savings_goals')).single;
      expect(raw['title'], '');
      await old.close();
      await DatabaseHelper.reset();
      await dir.delete(recursive: true);
    });
  });

  group('Cifrado y sesión', () {
    test('ningún texto ni monto queda en claro en la base', () async {
      final userId = await AuthService().register(
        name: 'Ana Secreta',
        email: 'ana@correo.com',
        password: 'secreta123',
      );
      await IncomeService().saveIncome(
        userId: userId,
        date: DateTime(2026, 12),
        amount: 7654321,
        description: 'Salario confidencial',
      );
      await ExpenseService().saveExpense(
        userId: userId,
        category: 'Salud',
        description: 'Consulta privada',
        amount: 123457,
        date: DateTime(2026, 12, 1),
      );
      final goalId = await SavingsGoalService().createGoal(
        userId: userId,
        title: 'Meta reservada',
        targetAmount: 999999,
        targetDate: DateTime(2030),
      );
      await SavingsGoalService().addSavings(
        userId: userId,
        goalId: goalId,
        amount: 4321,
      );

      final db = await DatabaseHelper.instance.database;
      final dump = StringBuffer();
      for (final table in [
        'users',
        'monthly_income',
        'movements',
        'savings_goals',
        'savings_contributions',
      ]) {
        for (final row in await db.query(table)) {
          for (final value in row.values) {
            dump.writeln(
              value is Uint8List ? latin1.decode(value) : value.toString(),
            );
          }
        }
      }
      final text = dump.toString();
      for (final secret in [
        'Ana Secreta',
        'Salario confidencial',
        'Consulta privada',
        'Salud',
        'Meta reservada',
        '7654321',
        '123457',
        '999999',
        '4321',
      ]) {
        expect(text.contains(secret), isFalse, reason: secret);
      }
    });

    test('sin la sesión abierta no se pueden leer los datos', () async {
      final userId = await AuthService().register(
        name: 'Ana',
        email: 'ana@correo.com',
        password: 'secreta123',
      );
      await IncomeService().saveIncome(
        userId: userId,
        date: DateTime(2026, 12),
        amount: 1000,
      );
      DataVault.lockAll();
      await expectLater(
        IncomeService().getIncomes(userId),
        throwsA(isA<AppException>()),
      );
    });

    test('la sesión recordada se recupera solo con su token', () async {
      final auth = AuthService();
      final ana = await auth.register(
        name: 'Ana',
        email: 'ana@correo.com',
        password: 'secreta123',
      );
      final luis = await auth.register(
        name: 'Luis',
        email: 'luis@correo.com',
        password: 'secreta123',
      );
      await SessionService().save(ana);
      DataVault.lockAll();

      final restored = await SessionService().restore();
      expect(restored?.id, ana);
      expect(restored?.name, 'Ana');
      expect(DataVault.isUnlocked(luis), isFalse);

      // Un valor falsificado (como el formato anterior, con el id de otra
      // cuenta) no abre ninguna sesión.
      DataVault.lockAll();
      FlutterSecureStorage.setMockInitialValues({
        'nuevodia_session': base64Encode(List.filled(32, 7)),
      });
      expect(await SessionService().restore(), isNull);
      FlutterSecureStorage.setMockInitialValues({
        'nuevodia_session': '{"userId":$luis,"expiresAt":"2099-01-01"}',
      });
      expect(await SessionService().restore(), isNull);
      expect(DataVault.isUnlocked(luis), isFalse);
    });

    test('olvidar la sesión mientras se guarda no la deja guardada', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final userId = await AuthService().register(
        name: 'Ana',
        email: 'orden@correo.com',
        password: 'secreta123',
      );
      final saving = SessionService().save(userId);
      await SessionService().clear();
      await saving;
      expect(await SessionService().hasSavedSession(), isFalse);
      final db = await DatabaseHelper.instance.database;
      expect(await db.query('sessions'), isEmpty);
    });

    test('la sesión vence y cambiar la contraseña la cierra', () async {
      final auth = AuthService();
      final userId = await auth.register(
        name: 'Ana',
        email: 'ana@correo.com',
        password: 'secreta123',
      );
      var now = DateTime(2026, 12, 1);
      await SessionService(clock: () => now).save(userId);
      now = now.add(SessionService.duration + const Duration(minutes: 1));
      expect(await SessionService(clock: () => now).restore(), isNull);

      await auth.login(email: 'ana@correo.com', password: 'secreta123');
      await SessionService().save(userId);
      await auth.changePassword(
        userId: userId,
        currentPassword: 'secreta123',
        newPassword: 'nueva12345',
      );
      expect(await SessionService().restore(), isNull);
    });

    test('el cifrado detecta datos alterados o movidos de tabla', () {
      final cipher = DataCipher.random();
      final data = cipher.encryptJson({'amount': 10}, 'movements');
      expect(cipher.decryptJson(data, 'movements'), {'amount': 10});
      expect(
        () => cipher.decryptJson(data, 'monthly_income'),
        throwsA(isA<DecryptionException>()),
      );
      final altered = Uint8List.fromList(data)..[data.length - 1] ^= 1;
      expect(
        () => cipher.decryptJson(altered, 'movements'),
        throwsA(isA<DecryptionException>()),
      );
      expect(
        () => DataCipher.random().decryptJson(data, 'movements'),
        throwsA(isA<DecryptionException>()),
      );
    });
  });

  group('Validaciones y errores', () {
    test('los servicios validan formato y longitud sin depender de la '
        'interfaz', () async {
      final userId = await _createUser();
      await expectLater(
        IncomeService().saveIncome(
          userId: userId,
          date: DateTime(2100),
          amount: 10,
        ),
        throwsArgumentError,
      );
      await expectLater(
        ExpenseService().saveExpense(
          userId: userId,
          category: 'Otros',
          description: 'x' * 500,
          amount: 10,
          date: DateTime(2026, 12, 1),
        ),
        throwsA(isA<AppException>()),
      );
      expect(AuthService.nameProblem('n' * 100), isNotNull);
      expect(AuthService.passwordProblem('a1${'b' * 200}'), isNotNull);
    });

    test('los errores técnicos no se muestran al usuario', () {
      expect(
        friendlyError(const AppException('Mensaje claro')),
        'Mensaje claro',
      );
      expect(friendlyError(ArgumentError('Valor inválido')), 'Valor inválido');
      expect(
        friendlyError(Exception('SqliteException(1): no such table: users')),
        genericErrorMessage,
      );
    });
  });
}

Future<double> _incomeTotal(int userId, DateTime month) async {
  final incomes = await IncomeService().getIncomes(userId, month: month);
  return incomes.fold<double>(0, (sum, i) => sum + i.amount);
}

Future<String> pbkdf2ForTest(
  String password,
  String salt,
  int iterations,
) async {
  final hmac = Hmac(sha256, utf8.encode(password));
  var u = hmac.convert([...utf8.encode(salt), 0, 0, 0, 1]).bytes;
  final result = List<int>.from(u);
  for (var i = 1; i < iterations; i++) {
    u = hmac.convert(u).bytes;
    for (var j = 0; j < result.length; j++) {
      result[j] ^= u[j];
    }
  }
  return result.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// Usuario de prueba con su clave de datos abierta.
Future<int> _createUser() async {
  final db = await DatabaseHelper.instance.database;
  final id = await db.insert('users', {
    'name': 'Prueba',
    'email': 'prueba${DateTime.now().microsecondsSinceEpoch}@correo.com',
    'password_hash': 'x',
    'salt': 'x',
    'created_at': DateTime.now().toIso8601String(),
  });
  DataVault.unlock(id, DataCipher.random());
  return id;
}
