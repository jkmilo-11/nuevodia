import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();

  static Future<Database>? _database;

  /// Versión actual del esquema. Cada cambio de tablas suma 1 y agrega su
  /// paso en [_migrations].
  static const int schemaVersion = 6;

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
    3: _migrateToVersion3,
    4: _migrateToVersion4,
    5: _migrateToVersion5,
    6: _migrateToVersion6,
  };

  /// Tablas con datos de la cuenta que se guardan cifrados en la columna
  /// `data`. El valor también es el contexto del cifrado.
  static const List<String> encryptedTables = [
    'monthly_income',
    'movements',
    'savings_goals',
    'savings_contributions',
  ];

  /// Versión 6: cuentas que se abren con Google. `wrapped_key` es la clave de
  /// datos envuelta con un secreto que solo guarda el almacén del teléfono.
  static Future<void> _migrateToVersion6(Database db) async {
    await db.execute('''
      CREATE TABLE google_links (
        user_id INTEGER PRIMARY KEY,
        google_id TEXT NOT NULL UNIQUE,
        wrapped_key BLOB NOT NULL,
        FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
      )
    ''');
  }

  /// Versión 5: cada ingreso tiene su fecha. Los que ya existían solo
  /// guardaban el mes: quedan con el día 1 de ese mes.
  static Future<void> _migrateToVersion5(Database db) async {
    await db.execute(
      "ALTER TABLE monthly_income ADD COLUMN date TEXT NOT NULL DEFAULT ''",
    );
    await db.execute("UPDATE monthly_income SET date = month || '-01'");
    await db.execute(
      'CREATE INDEX idx_income_user_date ON monthly_income(user_id, date)',
    );
  }

  /// Versión 4: datos cifrados por cuenta, sesiones con token e intentos
  /// fallidos de inicio de sesión que sobreviven a una recarga.
  ///
  /// - `users.data_key`: clave de datos de la cuenta, envuelta con una clave
  ///   derivada de la contraseña. `users.profile`: el nombre, cifrado.
  /// - `data` en cada tabla de [encryptedTables]: montos, descripciones,
  ///   categorías y títulos, cifrados con la clave de la cuenta. Las
  ///   columnas antiguas quedan con valores vacíos (0 o '') una vez que la
  ///   cuenta se migra, lo que ocurre en su siguiente inicio de sesión
  ///   (solo entonces se conoce la contraseña). En claro quedan solo las
  ///   fechas, el mes y el tipo de movimiento, que se usan para filtrar.
  /// - `sessions`: sesiones recordadas. Se guarda el hash del token y la
  ///   clave de datos envuelta con una clave derivada del token, que solo
  ///   conoce el dispositivo.
  static Future<void> _migrateToVersion4(Database db) async {
    await db.execute('ALTER TABLE users ADD COLUMN data_key BLOB');
    await db.execute('ALTER TABLE users ADD COLUMN profile BLOB');
    for (final table in encryptedTables) {
      await db.execute('ALTER TABLE $table ADD COLUMN data BLOB');
    }
    await db.execute('''
      CREATE TABLE sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        token_hash TEXT NOT NULL UNIQUE,
        wrapped_key BLOB NOT NULL,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL,
        FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX idx_sessions_user ON sessions(user_id)');
    await db.execute('''
      CREATE TABLE login_attempts (
        email TEXT PRIMARY KEY,
        failures INTEGER NOT NULL,
        locked_until TEXT
      )
    ''');
  }

  /// Versión 3: historial de aportes y retiros de las metas de ahorro, e
  /// índices para que las consultas por usuario y fecha no recorran toda
  /// la tabla. El dinero ya ahorrado en cada meta pasa a ser un primer
  /// aporte con la fecha de creación de la meta.
  static Future<void> _migrateToVersion3(Database db) async {
    await db.execute('''
      CREATE TABLE savings_contributions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        goal_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        date TEXT NOT NULL,
        FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE,
        FOREIGN KEY(goal_id) REFERENCES savings_goals(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      INSERT INTO savings_contributions (user_id, goal_id, amount, date)
      SELECT user_id, id, saved_amount, substr(created_at, 1, 10)
      FROM savings_goals
      WHERE saved_amount > 0
    ''');
    await db.execute(
      'CREATE INDEX idx_contributions_goal '
      'ON savings_contributions(goal_id, date)',
    );
    await db.execute(
      'CREATE INDEX idx_contributions_user_date '
      'ON savings_contributions(user_id, date)',
    );
    await db.execute(
      'CREATE INDEX idx_movements_user_type_date '
      'ON movements(user_id, type, date)',
    );
    await db.execute('CREATE INDEX idx_goals_user ON savings_goals(user_id)');
  }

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
