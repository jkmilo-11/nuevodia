import 'dart:io';

import 'package:crypto/crypto.dart';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:nuevodia/database/database_helper.dart';
import 'package:nuevodia/services/auth_service.dart';
import 'package:nuevodia/services/data_export_service.dart';
import 'package:nuevodia/services/income_service.dart';
import 'package:nuevodia/services/savings_goal_service.dart';

import 'helpers/test_database.dart';

void main() {
  setUp(useInMemoryDatabase);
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
      expect(user!['name'], 'Ana');
      expect(user.containsKey('password_hash'), isFalse);
      expect(user.containsKey('salt'), isFalse);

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
      expect(goal['saved_amount'], 0.3);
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
