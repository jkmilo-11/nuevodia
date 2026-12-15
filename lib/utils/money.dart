import 'package:intl/intl.dart';

// Números con punto de miles y coma decimal (es_CO). El símbolo se pone
// delante, como se escribe en Colombia: `$ 4.050.000`.
final NumberFormat _whole = NumberFormat('#,##0', 'es_CO');
final NumberFormat _cents = NumberFormat('#,##0.00', 'es_CO');

/// Muestra un monto con separador de miles. Solo usa decimales cuando el
/// valor los tiene (los pesos casi nunca los llevan).
String formatMoney(num value) {
  final hasCents = (value * 100).round() % 100 != 0;
  final number = (hasCents ? _cents : _whole).format(value.abs());
  return '${value < 0 ? '-' : ''}\$ $number';
}
