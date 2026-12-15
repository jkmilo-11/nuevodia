import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuevodia/widgets/currency_input_formatter.dart';

TextEditingValue _type(String oldText, String newText) =>
    const CurrencyInputFormatter().formatEditUpdate(
      TextEditingValue(
        text: oldText,
        selection: TextSelection.collapsed(offset: oldText.length),
      ),
      TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: newText.length),
      ),
    );

void main() {
  test('agrupa miles con punto y usa coma decimal', () {
    final result = _type('', '1234567,89');
    expect(result.text, '1.234.567,89');
    expect(result.selection.extentOffset, result.text.length);
    expect(parseCurrencyText(result.text), 1234567.89);
  });

  test('sigue agrupando al escribir otro dígito', () {
    expect(_type('1.234', '1.2345').text, '12.345');
  });

  test('un punto escrito al final se convierte en coma decimal', () {
    expect(_type('1.234', '1.234.').text, '1.234,');
    expect(parseCurrencyText('1.234,'), 1234);
  });

  test('admite como máximo dos decimales y una sola coma', () {
    expect(formatCurrencyText('12,345'), '12,34');
    expect(formatCurrencyText('1,2,3'), '1,23');
  });

  test('mantiene el cursor junto al dígito editado', () {
    // Se escribe un 9 entre el 1 y el 2 de "1.234".
    final result = const CurrencyInputFormatter().formatEditUpdate(
      const TextEditingValue(
        text: '1.234',
        selection: TextSelection.collapsed(offset: 1),
      ),
      const TextEditingValue(
        text: '19.234',
        selection: TextSelection.collapsed(offset: 2),
      ),
    );
    expect(result.text, '19.234');
    expect(result.selection.extentOffset, 2);
  });

  test('texto inicial a partir de un número guardado', () {
    expect(formatAmountForInput(4500000), '4.500.000');
    expect(formatAmountForInput(1234.5), '1.234,50');
    expect(formatAmountForInput(0.3), '0,30');
  });

  test('vacío o sin número no se puede convertir', () {
    expect(parseCurrencyText(''), isNull);
    expect(parseCurrencyText(r'$ '), isNull);
  });
}
