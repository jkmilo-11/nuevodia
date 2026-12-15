import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();

  static Future<Database>? _database;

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
      version: 1,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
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
      },
    );
  }
}
