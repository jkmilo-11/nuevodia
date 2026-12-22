import 'package:material_ui/material_ui.dart';

import '../models/category.dart';
import '../models/monthly_summary.dart';
import '../services/summary_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/error_message.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/skeleton.dart';
import '../widgets/financial_charts.dart';

/// Recomendaciones y presupuesto 50/30/20 del mes, en una sola pantalla.
class AnalysisTab extends StatefulWidget {
  const AnalysisTab({super.key});

  @override
  State<AnalysisTab> createState() => _AnalysisTabState();
}

class _AnalysisTabState extends State<AnalysisTab>
    with ReloadOnAppChange<AnalysisTab> {
  MonthlySummary? _summary;
  String? _error;

  @override
  Future<void> reload() async {
    final app = AppScope.read(context);
    final key = loadKey;
    try {
      final summary = await SummaryService().getMonthlySummary(
        app.currentUser.id,
        app.month,
      );
      if (!mounted || key != loadKey) return;
      setState(() {
        _summary = summary;
        _error = null;
      });
    } catch (e) {
      if (mounted && key == loadKey) setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    if (summary == null) {
      return _error != null
          ? EmptyState(
              icon: Icons.error_outline,
              message: 'No se pudo cargar el análisis: $_error',
              actionLabel: 'Reintentar',
              onAction: reload,
            )
          : Skeleton.list();
    }

    final tips = SummaryService().recommendations(summary);
    return AppListView(
      onRefresh: reload,
      children: [
        const _SectionTitle('Recomendaciones'),
        Card(
          child: Column(
            children: [
              for (final tip in tips)
                ListTile(
                  leading: const Icon(
                    Icons.tips_and_updates_outlined,
                    color: AppColors.brand,
                  ),
                  title: Text(tip),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const _SectionTitle('Presupuesto 50/30/20'),
        Text(
          'Una guía sencilla: la mitad de lo que entra para lo necesario, '
          'un 30 % para gustos y un 20 % para ahorrar.',
          style: TextStyle(color: Colors.grey.shade700),
        ),
        const SizedBox(height: 8),
        if (summary.totalIncome <= 0)
          const Card(
            child: ListTile(
              leading: Icon(Icons.info_outline),
              title: Text(
                'Registra tus ingresos del mes para calcular tu presupuesto.',
              ),
            ),
          )
        else ...[
          _BudgetCard(
            title: 'Necesidades (50 %)',
            detail:
                'Vivienda, alimentación, transporte, servicios, salud y '
                'educación',
            spent: summary.needsExpenses,
            limit: summary.needsLimit,
            color: AppColors.income,
          ),
          _BudgetCard(
            title: 'Deseos (30 %)',
            detail: 'Entretenimiento y otros gastos',
            spent: summary.wantsExpenses,
            limit: summary.wantsLimit,
            color: AppColors.expense,
          ),
          _BudgetCard(
            title: 'Ahorro (20 %)',
            detail: 'Aportes a tus metas este mes',
            spent: summary.netSavings,
            limit: summary.savingsTarget,
            color: AppColors.savings,
            isSavings: true,
          ),
        ],
        const SizedBox(height: 16),
        ExpensesByCategoryChart(summary: summary),
        if (summary.categoryTotals.isNotEmpty) ...[
          const SizedBox(height: 8),
          const _SectionTitle('Gastos por categoría'),
          Card(
            child: Column(
              children: [
                for (final c in summary.categoryTotals)
                  ListTile(
                    leading: Icon(
                      ExpenseCategory.byName(c.category).icon,
                      color: AppColors.brand,
                    ),
                    title: Text(c.category),
                    subtitle: Text(c.group.label),
                    trailing: Text(
                      formatMoney(c.total),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({
    required this.title,
    required this.detail,
    required this.spent,
    required this.limit,
    required this.color,
    this.isSavings = false,
  });

  final String title;
  final String detail;
  final double spent;
  final double limit;
  final Color color;
  final bool isSavings;

  @override
  Widget build(BuildContext context) {
    final ratio = limit > 0 ? spent / limit : 0.0;
    final over = !isSavings && ratio > 1;
    final difference = (limit - spent).abs();
    final String status;
    if (isSavings) {
      status = spent >= limit
          ? '¡Cumpliste el ahorro recomendado!'
          : 'Te faltan ${formatMoney(difference)} para el 20 %';
    } else {
      status = over
          ? 'Te pasaste por ${formatMoney(difference)}'
          : 'Te quedan ${formatMoney(difference)}';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              detail,
              style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
            ),
            const SizedBox(height: 10),
            Semantics(
              label: '$title: ${(ratio * 100).round()} por ciento',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: ratio.clamp(0.0, 1.0),
                  minHeight: 10,
                  color: over ? Colors.red.shade700 : color,
                  backgroundColor: color.withValues(alpha: 0.15),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${formatMoney(spent)} de ${formatMoney(limit)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              status,
              style: TextStyle(
                color: over ? Colors.red.shade700 : Colors.grey.shade800,
                fontWeight: over ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
