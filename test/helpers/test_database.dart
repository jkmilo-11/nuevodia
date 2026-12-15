import 'package:nuevodia/database/database_helper.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Usa una base de datos SQLite en memoria, nueva para cada prueba.
Future<void> useInMemoryDatabase() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  await DatabaseHelper.reset();
  DatabaseHelper.databasePath = inMemoryDatabasePath;
}
