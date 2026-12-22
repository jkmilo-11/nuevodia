/// Separa un CSV en filas y columnas. Reconoce `;` (Excel en español) o `,`
/// como separador según la primera línea, y campos entre comillas.
List<List<String>> parseCsv(String input) {
  final text = input.startsWith('\uFEFF') ? input.substring(1) : input;
  final firstLine = text.split(RegExp(r'[\r\n]')).first;
  final separator =
      ';'.allMatches(firstLine).length >= ','.allMatches(firstLine).length
      ? ';'
      : ',';

  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;

  void endField() {
    row.add(field.toString());
    field.clear();
  }

  void endRow() {
    endField();
    rows.add(row);
    row = [];
  }

  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (quoted) {
      if (char != '"') {
        field.write(char);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        field.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (char == '"' && field.isEmpty) {
      quoted = true;
    } else if (char == separator) {
      endField();
    } else if (char == '\n') {
      endRow();
    } else if (char != '\r') {
      field.write(char);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

/// Lee un monto como `1500,50`, `1.500,50`, `1,500.50` o `$ 1.500`.
/// Devuelve `null` si no es un número.
double? parseCsvAmount(String input) {
  var text = input.replaceAll(RegExp(r'[\s$]'), '');
  if (!RegExp(r'^-?\d[\d.,]*$').hasMatch(text)) return null;
  // El último separador es el decimal solo si le siguen 1 o 2 dígitos; si
  // le siguen 3, separa miles.
  final decimal = RegExp(r'[.,](\d{1,2})$').firstMatch(text);
  final whole = decimal == null ? text : text.substring(0, decimal.start);
  text = whole.replaceAll(RegExp('[.,]'), '');
  return double.tryParse(decimal == null ? text : '$text.${decimal.group(1)}');
}

/// Lee `2026-12-22`, `22/12/2026`, o `2026-12` (día 1 de ese mes).
DateTime? parseCsvDate(String input) {
  final text = input.trim();
  final iso = RegExp(r'^(\d{4})-(\d{1,2})(?:-(\d{1,2}))?$').firstMatch(text);
  final local = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(text);
  final int year, month, day;
  if (iso != null) {
    year = int.parse(iso.group(1)!);
    month = int.parse(iso.group(2)!);
    day = int.parse(iso.group(3) ?? '1');
  } else if (local != null) {
    day = int.parse(local.group(1)!);
    month = int.parse(local.group(2)!);
    year = int.parse(local.group(3)!);
  } else {
    return null;
  }
  final date = DateTime(year, month, day);
  // DateTime corrige fechas imposibles (31 de febrero): aquí se rechazan.
  return date.month == month && date.day == day ? date : null;
}
