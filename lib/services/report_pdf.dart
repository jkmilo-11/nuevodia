import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../utils/dates.dart';
import '../utils/money.dart';
import 'analysis_service.dart';

/// Letras que las fuentes básicas del PDF no tienen se cambian por `?`, para
/// que una descripción con un emoji no impida crear el informe.
String _latin(String text) => String.fromCharCodes([
  for (final rune in text.runes)
    if (rune == 0xA0 || rune == 0x202F) 0x20 else rune <= 0xFF ? rune : 0x3F,
]);

/// Informe mensual en una hoja.
Future<Uint8List> buildReportPdf(MonthlyReport report, String userName) {
  const brand = PdfColor.fromInt(0xFF168B70);
  final document = pw.Document(title: 'Informe de NuevoDia');

  pw.Widget row(String label, String value, {bool bold = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 4),
    child: pw.Row(
      children: [
        pw.Expanded(
          child: pw.Text(
            _latin(label),
            style: pw.TextStyle(fontWeight: bold ? pw.FontWeight.bold : null),
          ),
        ),
        pw.Text(
          _latin(value),
          style: pw.TextStyle(fontWeight: bold ? pw.FontWeight.bold : null),
        ),
      ],
    ),
  );
  pw.Widget section(String title) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 18, bottom: 4),
    child: pw.Text(
      _latin(title),
      style: pw.TextStyle(
        fontSize: 15,
        color: brand,
        fontWeight: pw.FontWeight.bold,
      ),
    ),
  );

  document.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.letter,
      margin: const pw.EdgeInsets.all(48),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'NuevoDia',
            style: pw.TextStyle(
              fontSize: 14,
              color: brand,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            _latin('Informe de ${monthLabel(report.month).toLowerCase()}'),
            style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(
            _latin(
              report.isPartial
                  ? '$userName. El mes aún no termina: datos hasta '
                        '${formatDate(DateTime.now())}.'
                  : userName,
            ),
          ),
          section('Resumen'),
          row('Ganaste', formatMoney(report.income), bold: true),
          row('   Ingresos activos', formatMoney(report.activeIncome)),
          row('   Ingresos pasivos', formatMoney(report.passiveIncome)),
          row('Gastaste', formatMoney(report.spent), bold: true),
          row('Ahorraste en metas', formatMoney(report.saved), bold: true),
          row(
            report.left < 0 ? 'Te faltó' : 'Te sobró',
            formatMoney(report.left.abs()),
            bold: true,
          ),
          section('Saldo'),
          row('Al empezar el mes', formatMoney(report.openingBalance)),
          row(
            report.isPartial ? 'Hasta hoy' : 'Al terminar el mes',
            formatMoney(report.closingBalance),
          ),
          if (report.topCategories.isNotEmpty) ...[
            section('En qué gastaste más'),
            for (final c in report.topCategories)
              row(c.category, formatMoney(c.total)),
          ],
          if (report.biggestExpense case final expense?) ...[
            section('Gasto más grande'),
            row(
              '${expense.description} (${formatDate(expense.date)})',
              formatMoney(expense.amount),
            ),
          ],
          if (report.previousIncome != null) ...[
            section('Mes anterior'),
            row('Ganaste', formatMoney(report.previousIncome!)),
            row('Gastaste', formatMoney(report.previousSpent!)),
          ],
        ],
      ),
    ),
  );
  return document.save();
}
