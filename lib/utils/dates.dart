import 'package:intl/intl.dart';

/// Primer día del mes de [date] (sin hora).
DateTime startOfMonth(DateTime date) => DateTime(date.year, date.month);

/// Clave de mes que usa la base de datos: `2026-12`.
String monthKey(DateTime month) =>
    '${month.year}-${month.month.toString().padLeft(2, '0')}';

/// Convierte `2026-12` en una fecha (1 de diciembre de 2026).
DateTime parseMonthKey(String key) {
  final parts = key.split('-');
  return DateTime(int.parse(parts[0]), int.parse(parts[1]));
}

/// Rango de fechas `[inicio, fin)` de un mes, como texto `AAAA-MM-DD`,
/// listo para filtrar la columna `date` de la base de datos.
({String start, String end}) monthDateRange(DateTime month) {
  final next = DateTime(month.year, month.month + 1);
  return (start: '${monthKey(month)}-01', end: '${monthKey(next)}-01');
}

/// "Diciembre 2026".
String monthLabel(DateTime month) {
  final text = DateFormat('MMMM y', 'es').format(month);
  return text[0].toUpperCase() + text.substring(1);
}

/// "Diciembre 2026" a partir de `2026-12`.
String monthLabelFromKey(String key) => monthLabel(parseMonthKey(key));

/// "15/12/2026".
String formatDate(DateTime date) => DateFormat('dd/MM/y', 'es').format(date);

/// Fecha `AAAA-MM-DD` para guardar en la base de datos.
String dateKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
