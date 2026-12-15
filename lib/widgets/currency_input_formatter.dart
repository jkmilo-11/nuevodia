import 'package:flutter/services.dart';

/// Separadores colombianos: punto para miles y coma para decimales.
const String _thousands = '.';
const String _decimal = ',';

/// Da formato a un texto de monto mientras se escribe: `4500000` se ve
/// como `4.500.000` y `1234,5` como `1.234,5`.
///
/// Los puntos siempre se tratan como separador de miles. Si el usuario
/// escribe un punto al final (como en el teclado numérico del computador),
/// se convierte en coma decimal.
String formatCurrencyText(String value) {
  final normalized = _normalize(value);
  if (normalized.isEmpty) return '';
  final commaIndex = normalized.indexOf(_decimal);
  final integerDigits = commaIndex < 0
      ? normalized
      : normalized.substring(0, commaIndex);
  final grouped = _group(_trimLeadingZeros(integerDigits));
  if (commaIndex < 0) return grouped;
  final fraction = normalized.substring(commaIndex + 1);
  return '${grouped.isEmpty ? '0' : grouped}$_decimal$fraction';
}

/// Convierte el texto de un campo de monto en número. Devuelve `null`
/// si está vacío o no es un número.
double? parseCurrencyText(String value) {
  final normalized = _normalize(value);
  if (normalized.isEmpty || normalized == _decimal) return null;
  return double.tryParse(normalized.replaceAll(_decimal, '.'));
}

/// Texto inicial de un campo de monto a partir de un número guardado.
String formatAmountForInput(num value) {
  final cents = (value * 100).round();
  final whole = (cents ~/ 100).toString();
  final fraction = (cents % 100).toString().padLeft(2, '0');
  final text = cents % 100 == 0 ? whole : '$whole$_decimal$fraction';
  return formatCurrencyText(text);
}

/// Deja solo dígitos y una coma decimal (máximo 2 decimales).
String _normalize(String value) {
  final buffer = StringBuffer();
  var seenDecimal = false;
  var fractionDigits = 0;
  for (final char in value.split('')) {
    if (char == _decimal) {
      if (seenDecimal) continue;
      seenDecimal = true;
      buffer.write(char);
    } else if (RegExp(r'\d').hasMatch(char)) {
      if (seenDecimal) {
        if (fractionDigits == 2) continue;
        fractionDigits++;
      }
      buffer.write(char);
    }
  }
  return buffer.toString();
}

String _trimLeadingZeros(String digits) {
  final trimmed = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  return trimmed;
}

String _group(String digits) =>
    digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => _thousands);

class CurrencyInputFormatter extends TextInputFormatter {
  const CurrencyInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var text = newValue.text;
    var cursor = newValue.selection.isValid
        ? newValue.selection.extentOffset.clamp(0, text.length)
        : text.length;

    // Un punto recién escrito al final se toma como coma decimal.
    final typedTrailingPoint =
        text.endsWith(_thousands) &&
        text.length == oldValue.text.length + 1 &&
        text.startsWith(oldValue.text) &&
        !oldValue.text.contains(_decimal);
    if (typedTrailingPoint) {
      text = '${text.substring(0, text.length - 1)}$_decimal';
    }

    final formatted = formatCurrencyText(text);

    // Se ubica el cursor después de la misma cantidad de dígitos (y de la
    // coma) que tenía antes del formato.
    final before = _normalize(text.substring(0, cursor));
    final significant = before.length;
    var position = 0;
    var seen = 0;
    while (position < formatted.length && seen < significant) {
      if (formatted[position] != _thousands) seen++;
      position++;
    }
    // Si se quitaron ceros a la izquierda, el cursor no pasa del final.
    cursor = position.clamp(0, formatted.length);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: cursor),
    );
  }
}
