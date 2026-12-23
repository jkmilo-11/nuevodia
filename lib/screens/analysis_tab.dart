import 'package:material_ui/material_ui.dart';

import '../models/monthly_summary.dart';
import '../models/wallet.dart';
import '../services/analysis_service.dart';
import '../services/summary_service.dart';
import '../services/wallet_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../utils/error_message.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/skeleton.dart';
import 'report_screen.dart';
import '../widgets/financial_charts.dart';

/// Cómo va el dinero hoy, esta semana y este mes, con recomendaciones y el
/// presupuesto 50/30/20 como guía opcional.
class AnalysisTab extends StatefulWidget {
  const AnalysisTab({super.key});

  @override
  State<AnalysisTab> createState() => _AnalysisTabState();
}

class _AnalysisTabState extends State<AnalysisTab>
    with ReloadOnAppChange<AnalysisTab> {
  MonthlySummary? _summary;
  DailyAnalysis? _analysis;
  List<WalletTotals> _wallets = const [];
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
      final analysis = await AnalysisService().getAnalysis(
        app.currentUser.id,
        app.month,
      );
      final wallets = await WalletService().getMonthTotals(
        app.currentUser.id,
        app.month,
      );
      if (!mounted || key != loadKey) return;
      setState(() {
        _analysis = analysis;
        _wallets = wallets;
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
    final analysis = _analysis;
    if (summary == null || analysis == null) {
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
        if (analysis.isCurrentMonth) ...[
          _AllowanceCard(analysis: analysis),
          const SizedBox(height: 12),
        ],
        _PeriodsCard(analysis: analysis, month: summary.month),
        const SizedBox(height: 12),
        _SpendingPaceCard(analysis: analysis, month: summary.month),
        const SizedBox(height: 12),
        if (_wallets.any((w) => w.wallet.isNotEmpty)) ...[
          _WalletsCard(totals: _wallets),
          const SizedBox(height: 12),
        ],
        if (summary.totalIncome > 0) ...[
          _IncomeSourcesCard(summary: summary),
          const SizedBox(height: 12),
        ],
        Card(
          child: ListTile(
            leading: const Icon(
              Icons.description_outlined,
              color: AppColors.brand,
            ),
            title: Text(
              'Informe de ${monthLabel(summary.month).toLowerCase()}',
            ),
            subtitle: const Text('Ganaste, gastaste, ahorraste y te sobró.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openMonthlyReport(context, summary.month),
          ),
        ),
        const SizedBox(height: 16),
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
        ExpensesByCategoryChart(summary: summary),
        const SizedBox(height: 16),
        Card(
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            leading: const Icon(Icons.pie_chart_outline),
            title: const Text('Guía 50/30/20'),
            subtitle: const Text(
              'Opcional: la mitad de lo que entra para lo necesario, 30 % '
              'para gustos y 20 % para ahorrar.',
            ),
            childrenPadding: const EdgeInsets.all(8),
            children: [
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
            ],
          ),
        ),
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

/// "Puedes gastar hoy".
class _AllowanceCard extends StatelessWidget {
  const _AllowanceCard({required this.analysis});

  final DailyAnalysis analysis;

  @override
  Widget build(BuildContext context) {
    final left = (analysis.leftToday * 100).round() / 100;
    final String detail;
    if (analysis.dailyAllowance == 0) {
      detail =
          'No tienes saldo disponible. Registra un ingreso o aplaza los '
          'gastos que puedas.';
    } else if (left < 0) {
      detail =
          'Hoy gastaste ${formatMoney(analysis.spentToday)}. Para llegar a '
          'fin de mes, lo ideal era ${formatMoney(_round(analysis.dailyAllowance))}.';
    } else {
      detail = 'Así tu saldo alcanza hasta el último día del mes.';
    }
    return Card(
      color: left < 0 ? Colors.orange.shade50 : AppColors.brandLight,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(left < 0 ? 'Hoy te pasaste por' : 'Puedes gastar hoy'),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                formatMoney(_round(left.abs())),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(detail, style: TextStyle(color: Colors.grey.shade800)),
          ],
        ),
      ),
    );
  }

  /// Sin centavos: es una guía, no una cuenta exacta.
  static double _round(double value) => value.floorToDouble();
}

/// Entró, salió y quedó, por periodo.
class _PeriodsCard extends StatelessWidget {
  const _PeriodsCard({required this.analysis, required this.month});

  final DailyAnalysis analysis;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final periods = [
      if (analysis.isCurrentMonth) ...[
        ('Hoy', analysis.today),
        ('Esta semana', analysis.week),
        ('Este mes', analysis.month),
      ] else
        (monthLabel(month), analysis.month),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Column(
          children: [
            for (final (label, totals) in periods)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        _Figure('Entró', totals.income, AppColors.income),
                        _Figure('Salió', totals.spent, AppColors.expense),
                        if (totals.saved != 0)
                          _Figure('Ahorró', totals.saved, AppColors.savings),
                        _Figure(
                          'Quedó',
                          totals.left,
                          totals.left < 0 ? Colors.red.shade700 : null,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.amount, this.color);

  final String label;
  final double amount;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatMoney(amount),
              style: TextStyle(fontWeight: FontWeight.w600, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Gasto por día, promedio y comparación con el mes anterior.
class _SpendingPaceCard extends StatelessWidget {
  const _SpendingPaceCard({required this.analysis, required this.month});

  final DailyAnalysis analysis;
  final DateTime month;

  String? get _comparison {
    final previous = analysis.previousSpent;
    if (previous == null) return null;
    final name = monthLabel(DateTime(month.year, month.month - 1))
        .split(' ')
        .first
        .toLowerCase();
    final until = analysis.isCurrentMonth ? ' a esta altura del mes' : '';
    final difference = analysis.month.spent - previous;
    if (difference.abs() < 0.005) return 'Igual que en $name$until.';
    return '${formatMoney(difference.abs())} '
        '${difference > 0 ? 'más' : 'menos'} que en $name$until.';
  }

  @override
  Widget build(BuildContext context) {
    final comparison = _comparison;
    return DailySpendingChart(
      spentByDay: analysis.spentByDay,
      caption:
          'En promedio, ${formatMoney(analysis.averagePerDay.roundToDouble())} '
          'por día.${comparison == null ? '' : ' $comparison'}',
    );
  }
}

class _IncomeSourcesCard extends StatelessWidget {
  const _IncomeSourcesCard({required this.summary});

  final MonthlySummary summary;

  @override
  Widget build(BuildContext context) {
    final passiveShare = summary.passiveIncome / summary.totalIncome;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'De dónde vienen tus ingresos',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _Figure('Activos', summary.activeIncome, AppColors.income),
                _Figure('Pasivos', summary.passiveIncome, AppColors.savings),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Los pasivos son el ${(passiveShare * 100).round()} % de lo que '
              'entró.',
              style: TextStyle(color: Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lo que entró y salió en el mes con cada tipo de dinero.
class _WalletsCard extends StatelessWidget {
  const _WalletsCard({required this.totals});

  final List<WalletTotals> totals;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Por tipo de dinero',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            for (final total in totals)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(
                  children: [
                    Icon(
                      Wallet.icon(total.wallet),
                      color: AppColors.brand,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        Wallet.label(total.wallet),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    _Figure('Entró', total.income, AppColors.income),
                    const SizedBox(width: 8),
                    _Figure('Salió', total.spent, AppColors.expense),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
