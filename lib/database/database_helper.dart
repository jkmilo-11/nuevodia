import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();

  static Future<Database>? _database;

  /// Versión actual del esquema. Cada cambio de tablas suma 1 y agrega su
  /// paso en [_migrations].
  static const int schemaVersion = 2;

  /// Ruta de la base de datos. Las pruebas la cambian por una en memoria.
  @visibleForTesting
  static String databasePath = 'nuevodia.db';

  DatabaseHelper._init();

  /// Cierra la conexión actual (usado por las pruebas).
  @visibleForTesting
  static Future<void> reset() async {
    final db = _database;
    _database = null;
    await (await db)?.close();
  }

  /// Se guarda el Future (no la base ya abierta) para que varias consultas
  /// simultáneas al iniciar la app compartan una sola conexión.
  /// Si la apertura falla se descarta para reintentar en la próxima llamada.
  Future<Database> get database {
    return _database ??= _open().catchError((Object error) {
      _database = null;
      throw error;
    });
  }

  Future<Database> _open() {
    return openDatabase(
      databasePath,
      version: schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      // Una base nueva se crea con el esquema de la versión 1 y luego pasa
      // por todas las migraciones: así las instalaciones nuevas y las
      // actualizadas siempre terminan con exactamente el mismo esquema.
      onCreate: (db, version) async {
        await _createVersion1(db);
        await _migrate(db, 1, version);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        await _migrate(db, oldVersion, newVersion);
      },
    );
  }

  static Future<void> _migrate(Database db, int from, int to) async {
    for (var version = from + 1; version <= to; version++) {
      await _migrations[version]!(db);
    }
  }

  /// Pasos de migración: la clave es la versión a la que se llega.
  static final Map<int, Future<void> Function(Database)> _migrations = {
    2: _migrateToVersion2,
  };

  /// Versión 2: se permiten varios ingresos en el mismo mes (antes un
  /// segundo ingreso reemplazaba al primero sin avisar) y cada ingreso
  /// puede tener una descripción ("Salario", "Trabajo extra"...).
  static Future<void> _migrateToVersion2(Database db) async {
    await db.execute('''
      CREATE TABLE monthly_income_v2 (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        month TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        gross_income REAL NOT NULL,
        deductions REAL NOT NULL,
        net_income REAL NOT NULL,
        FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      INSERT INTO monthly_income_v2
        (id, user_id, month, gross_income, deductions, net_income)
      SELECT id, user_id, month, gross_income, deductions, net_income
      FROM monthly_income
    ''');
    await db.execute('DROP TABLE monthly_income');
    await db.execute('ALTER TABLE monthly_income_v2 RENAME TO monthly_income');
    await db.execute(
      'CREATE INDEX idx_income_user_month ON monthly_income(user_id, month)',
    );
  }

  static Future<void> _createVersion1(Database db) async {
    await db.execute('''
      CREATE TABLE users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL,
        salt TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE monthly_income (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        month TEXT NOT NULL,
        gross_income REAL NOT NULL,
        deductions REAL NOT NULL,
        net_income REAL NOT NULL,
        UNIQUE(user_id, month),
        FOREIGN KEY(user_id) REFERENCES users(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE movements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        type TEXT NOT NULL,
        category TEXT NOT NULL,
        description TEXT,
        amount REAL NOT NULL,
        date TEXT NOT NULL,
        FOREIGN KEY(user_id) REFERENCES users(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE savings_goals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        title TEXT NOT NULL,
        target_amount REAL NOT NULL,
        saved_amount REAL NOT NULL DEFAULT 0,
        target_date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY(user_id) REFERENCES users(id)
      )
    ''');
  }
}
