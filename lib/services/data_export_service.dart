import '../database/database_helper.dart';

/// Genera un respaldo en CSV con todos los datos de un usuario.
///
/// Se usa `;` como separador y coma decimal para que Excel en español
/// abra el archivo con las columnas y los números correctos.
class DataExportService {
  final DatabaseHelper _helper = DatabaseHelper.instance;

  Future<String> buildCsv(int userId) async {
    final db = await _helper.database;
    final rows = <List<String>>[
      ['Tipo', 'Fecha', 'Categoría o meta', 'Descripción', 'Monto'],
    ];

    final incomes = await db.query(
      'monthly_income',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'month, id',
    );
    for (final row in incomes) {
      rows.add([
        'Ingreso neto',
        row['month'] as String,
        '',
        (row['description'] as String?) ?? '',
        _number(row['net_income']),
      ]);
    }

    final expenses = await db.query(
      'movements',
      where: "user_id = ? AND type = 'expense'",
      whereArgs: [userId],
      orderBy: 'date, id',
    );
    for (final row in expenses) {
      rows.add([
        'Gasto',
        row['date'] as String,
        row['category'] as String,
        (row['description'] as String?) ?? '',
        _number(row['amount']),
      ]);
    }

    rows.addAll(await _savingsRows(userId));

    return rows.map((row) => row.map(_escape).join(';')).join('\r\n');
  }

  Future<List<List<String>>> _savingsRows(int userId) async {
    final db = await _helper.database;
    final goals = await db.query(
      'savings_goals',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'id',
    );
    return [
      for (final goal in goals) ...[
        [
          'Meta de ahorro (objetivo)',
          goal['target_date'] as String,
          goal['title'] as String,
          '',
          _number(goal['target_amount']),
        ],
        [
          'Meta de ahorro (ahorrado)',
          (goal['created_at'] as String).split('T').first,
          goal['title'] as String,
          '',
          _number(goal['saved_amount']),
        ],
      ],
    ];
  }

  static String _number(Object? value) {
    final number = (value as num).toDouble();
    final text = number == number.roundToDouble()
        ? number.toStringAsFixed(0)
        : number.toStringAsFixed(2);
    return text.replaceAll('.', ',');
  }

  static String _escape(String value) {
    if (value.contains(RegExp(r'[;"\r\n]'))) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
