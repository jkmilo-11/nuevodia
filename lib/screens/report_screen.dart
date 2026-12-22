import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../models/category.dart';
import '../services/analysis_service.dart';
import '../services/report_pdf.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../utils/error_message.dart';
import '../utils/file_saver/file_saver.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/skeleton.dart';

void openMonthlyReport(BuildContext context, DateTime month) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => ReportScreen(month: month)),
  );
}

/// Informe de un mes: cuánto se ganó, gastó, ahorró y sobró.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.month});

  final DateTime month;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen>
    with ReloadOnAppChange<ReportScreen> {
  MonthlyReport? _report;
  String? _error;
  bool _sharing = false;

  @override
  Future<void> reload() async {
    final app = AppScope.read(context);
    final key = loadKey;
    try {
      final report = await AnalysisService().getReport(
        app.currentUser.id,
        widget.month,
      );
      if (!mounted || key != loadKey) return;
      setState(() {
        _report = report;
        _error = null;
      });
    } catch (e) {
      if (mounted && key == loadKey) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _share(MonthlyReport report) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final result = await saveFile(
        'nuevodia-informe-${monthKey(report.month)}.pdf',
        await buildReportPdf(report, AppScope.read(context).currentUser.name),
        mimeType: 'application/pdf',
        subject:
            'Informe de NuevoDia, ${monthLabel(report.month).toLowerCase()}',
      );
      if (mounted && result == FileSaveResult.downloaded) {
        showAppMessage(context, 'Descargamos tu informe en PDF.');
      }
    } catch (e) {
      if (mounted) {
        showAppMessage(
          context,
          'No se pudo crear el informe: ${friendlyError(e)}',
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    return Scaffold(
      appBar: AppBar(
        title: Text('Informe de ${monthLabel(widget.month).toLowerCase()}'),
      ),
      body: report == null
          ? (_error == null
                ? Skeleton.list()
                : EmptyState(
                    icon: Icons.error_outline,
                    message: 'No se pudo cargar el informe: $_error',
                    actionLabel: 'Reintentar',
                    onAction: reload,
                  ))
          : AppListView(children: _content(report)),
    );
  }

  static String _compare(String verb, double now, double before) {
    final difference = now - before;
    if (difference.abs() < 0.005) return '$verb lo mismo';
    return difference > 0 ? '$verb más' : '$verb menos';
  }

  List<Widget> _content(MonthlyReport report) {
    if (report.movementCount == 0) {
      return const [
        EmptyState(
          icon: Icons.description_outlined,
          message: 'No hay movimientos en este mes.',
        ),
      ];
    }
    return [
      if (report.isPartial)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text('El mes aún no termina: estos son los datos hasta hoy.'),
        ),
      _Section(
        title: 'Resumen',
        rows: [
          _Row(
            'Ganaste',
            report.income,
            color: AppColors.income,
            detail:
                'Activos ${formatMoney(report.activeIncome)} · '
                'Pasivos ${formatMoney(report.passiveIncome)}',
          ),
          _Row('Gastaste', report.spent, color: AppColors.expense),
          _Row(
            'Ahorraste',
            report.saved,
            color: AppColors.savings,
            detail: 'Lo que apartaste en metas, menos los retiros',
          ),
          _Row(
            report.left < 0 ? 'Te faltó' : 'Te sobró',
            report.left.abs(),
            color: report.left < 0 ? Colors.red.shade700 : null,
          ),
        ],
      ),
      _Section(
        title: 'Saldo',
        rows: [
          _Row('Al empezar el mes', report.openingBalance),
          _Row(
            report.isPartial ? 'Hasta hoy' : 'Al terminar el mes',
            report.closingBalance,
          ),
        ],
      ),
      if (report.topCategories.isNotEmpty)
        _Section(
          title: 'En qué gastaste más',
          rows: [
            for (final c in report.topCategories)
              _Row(
                c.category,
                c.total,
                icon: ExpenseCategory.byName(c.category).icon,
              ),
          ],
        ),
      if (report.biggestExpense case final expense?)
        _Section(
          title: 'Gasto más grande',
          rows: [
            _Row(
              expense.description,
              expense.amount,
              detail: formatDate(expense.date),
            ),
          ],
        ),
      if (report.previousIncome != null)
        _Section(
          title: 'Frente al mes anterior',
          rows: [
            _Row(
              _compare('Ganaste', report.income, report.previousIncome!),
              (report.income - report.previousIncome!).abs(),
            ),
            _Row(
              _compare('Gastaste', report.spent, report.previousSpent!),
              (report.spent - report.previousSpent!).abs(),
            ),
          ],
        ),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: _sharing ? null : () => _share(report),
        icon: const Icon(kIsWeb ? Icons.download : Icons.share),
        label: const Text(kIsWeb ? 'Descargar PDF' : 'Compartir PDF'),
      ),
    ];
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.rows});

  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            ...rows,
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.amount, {this.detail, this.color, this.icon});

  final String label;
  final double amount;
  final String? detail;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      leading: icon == null ? null : Icon(icon, color: AppColors.brand),
      title: Text(label, style: const TextStyle(fontSize: 15)),
      subtitle: detail == null ? null : Text(detail!),
      trailing: Text(
        formatMoney(amount),
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
