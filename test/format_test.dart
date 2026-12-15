import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:nuevodia/utils/dates.dart';
import 'package:nuevodia/utils/money.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  test('dinero en formato colombiano', () {
    expect(formatMoney(4050000), r'$ 4.050.000');
    expect(formatMoney(1234.5), r'$ 1.234,50');
    expect(formatMoney(-2500), r'-$ 2.500');
  });

  test('meses y fechas en español', () {
    expect(monthLabel(DateTime(2026, 12)), 'Diciembre 2026');
    expect(monthLabelFromKey('2026-01'), 'Enero 2026');
    expect(formatDate(DateTime(2026, 12, 5)), '05/12/2026');
    final range = monthDateRange(DateTime(2026, 12));
    expect(range.start, '2026-12-01');
    expect(range.end, '2027-01-01');
  });
}
