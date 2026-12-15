import 'package:crypto/crypto.dart';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nuevodia/database/database_helper.dart';
import 'package:nuevodia/services/auth_service.dart';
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

    test('no permite mover un ingreso a un mes ya registrado', () async {
      final userId = await _createUser();
      await service.saveIncome(
        userId: userId,
        month: '2026-11',
        grossIncome: 1000,
        deductions: 100,
      );
      final decemberId = await service.saveIncome(
        userId: userId,
        month: '2026-12',
        grossIncome: 2000,
        deductions: 200,
      );

      await expectLater(
        service.updateIncome(
          userId: userId,
          incomeId: decemberId,
          month: '2026-11',
          grossIncome: 2000,
          deductions: 200,
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Ya tienes un ingreso registrado para 2026-11'),
          ),
        ),
      );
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
