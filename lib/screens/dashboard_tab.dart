import 'package:material_ui/material_ui.dart';

import '../models/category.dart';
import '../models/expense.dart';
import '../models/income.dart';
import '../models/monthly_summary.dart';
import '../services/analysis_service.dart';
import '../services/expense_service.dart';
import '../services/income_service.dart';
import '../services/summary_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../utils/error_message.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/financial_charts.dart';
import '../widgets/forms/expense_form.dart';
import '../widgets/forms/income_form.dart';
import '../widgets/forms/opening_balance_form.dart';
import '../widgets/skeleton.dart';
import '../widgets/update_banner.dart';
import 'home_shell.dart';
import 'report_screen.dart';

/// Un gasto o un ingreso, para mezclarlos en "Últimos movimientos".
typedef _Movement = ({DateTime date, Income? income, Expense? expense});

class DashboardTab extends StatefulWidget {
  const DashboardTab({super.key, required this.onNavigate});

  /// Cambia de pestaña (1 = Gastos, 3 = Metas...).
  final ValueChanged<int> onNavigate;

  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab>
    with ReloadOnAppChange<DashboardTab> {
  MonthlySummary? _summary;
  List<_Movement> _movements = const [];
  String? _error;

  /// Los primeros días del mes se ofrece el informe del anterior.
  bool _lastMonthClosed = false;

  static DateTime _previousMonth(DateTime month) =>
      DateTime(month.year, month.month - 1);

  @override
  Future<void> reload() async {
    final app = AppScope.read(context);
    final key = loadKey;
    try {
      final results = await Future.wait([
        SummaryService().getMonthlySummary(app.currentUser.id, app.month),
        ExpenseService().getExpenses(app.currentUser.id, app.month),
        IncomeService().getIncomes(app.currentUser.id, month: app.month),
      ]);
      final report = DateTime.now().day <= 7
          ? await AnalysisService().getReport(
              app.currentUser.id,
              _previousMonth(app.month),
            )
          : null;
      if (!mounted || key != loadKey) return;
      setState(() {
        _lastMonthClosed = (report?.movementCount ?? 0) > 0;
        _summary = results[0] as MonthlySummary;
        _movements = <_Movement>[
          for (final e in results[1] as List<Expense>)
            (date: e.date, income: null, expense: e),
          for (final i in results[2] as List<Income>)
            (date: i.date, income: i, expense: null),
        ]..sort((a, b) => b.date.compareTo(a.date));
        _error = null;
      });
    } catch (e) {
      if (mounted && key == loadKey) setState(() => _error = friendlyError(e));
    }
  }

  /// Tocar un movimiento reciente lo abre para corregirlo.
  Future<void> _edit(_Movement movement) async {
    final income = movement.income;
    final saved = await showFormSheet<bool>(
      context,
      income != null
          ? IncomeForm(income: income)
          : ExpenseForm(expense: movement.expense),
    );
    if (saved == true && mounted) {
      showAppMessage(
        context,
        income != null ? 'Ingreso actualizado.' : 'Gasto actualizado.',
      );
    }
  }

  Future<void> _setOpeningBalance() async {
    final saved = await showFormSheet<bool>(
      context,
      OpeningBalanceForm(current: _summary?.balance.opening ?? 0),
    );
    if (saved == true && mounted) {
      showAppMessage(context, 'Saldo inicial guardado.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final summary = _summary;

    if (_error != null && summary == null) {
      return EmptyState(
        icon: Icons.error_outline,
        message: 'No se pudo cargar el resumen: $_error',
        actionLabel: 'Reintentar',
        onAction: reload,
      );
    }
    if (summary == null) {
      return Skeleton.dashboard();
    }

    final isCurrentMonth = app.isViewingCurrentMonth;
    final wide = MediaQuery.sizeOf(context).width >= HomeShell.wideLayoutWidth;
    final charts = [
      IncomeExpenseChart(summary: summary),
      ExpensesByCategoryChart(summary: summary),
    ];

    return AppListView(
      onRefresh: reload,
      children: [
        const UpdateBanner(),
        Text(
          '¡Hola, ${app.currentUser.firstName}!',
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          'Así va ${monthLabel(app.month).toLowerCase()}.',
          style: TextStyle(color: Colors.grey.shade700),
        ),
        const SizedBox(height: 16),
        _BalanceCard(
          summary: summary,
          movements: _movements,
          isCurrentMonth: isCurrentMonth,
          onSetOpening: _setOpeningBalance,
        ),
        if (isCurrentMonth && _lastMonthClosed)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(
                  Icons.description_outlined,
                  color: AppColors.brand,
                ),
                title: Text(
                  'Tu informe de ${monthLabel(_previousMonth(app.month)).toLowerCase()} '
                  'está listo',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    openMonthlyReport(context, _previousMonth(app.month)),
              ),
            ),
          ),
        const SizedBox(height: 16),
        Text(
          isCurrentMonth ? 'Este mes' : monthLabel(app.month),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        _StatGrid(summary: summary),
        const SizedBox(height: 16),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: charts[0]),
              const SizedBox(width: 12),
              Expanded(child: charts[1]),
            ],
          )
        else
          ...charts,
        SavingsProgressCard(
          summary: summary,
          onTap: () => widget.onNavigate(3),
        ),
        const SizedBox(height: 8),
        const Text(
          'Últimos movimientos',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (_movements.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Todavía no hay movimientos este mes. Toca + para registrar el '
              'primero.',
            ),
          )
        else
          Card(
            child: Column(
              children: [
                for (final movement in _movements.take(6))
                  _MovementTile(
                    movement: movement,
                    onTap: () => _edit(movement),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Saldo disponible, con lo que entró y salió hoy.
class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.summary,
    required this.movements,
    required this.isCurrentMonth,
    required this.onSetOpening,
  });

  final MonthlySummary summary;
  final List<_Movement> movements;
  final bool isCurrentMonth;
  final VoidCallback onSetOpening;

  @override
  Widget build(BuildContext context) {
    final balance = summary.balance;
    final available = balance.available;
    final negative = available < 0;
    final today = DateUtils.dateOnly(DateTime.now());
    final ofToday = movements.where((m) => DateUtils.isSameDay(m.date, today));
    final income = ofToday.fold(0.0, (sum, m) => sum + (m.income?.amount ?? 0));
    final spent = ofToday.fold(0.0, (sum, m) => sum + (m.expense?.amount ?? 0));
    const light = TextStyle(color: Colors.white, fontSize: 14);

    return Card(
      margin: EdgeInsets.zero,
      color: negative ? Colors.red.shade700 : AppColors.brand,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isCurrentMonth
                  ? 'Saldo disponible'
                  : 'Saldo al terminar ${monthLabel(summary.month).toLowerCase()}',
              style: light,
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                formatMoney(available),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (isCurrentMonth) ...[
              const SizedBox(height: 8),
              Text(
                income == 0 && spent == 0
                    ? 'Hoy no has registrado movimientos.'
                    : 'Hoy: entró ${formatMoney(income)} · '
                          'salió ${formatMoney(spent)}',
                style: light,
              ),
            ],
            if (negative)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Has gastado más de lo que registraste. Revisa si falta un '
                  'ingreso o el dinero que tenías al empezar.',
                  style: light,
                ),
              ),
            if (negative || !balance.hasFunds)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white),
                  ),
                  onPressed: onSetOpening,
                  child: const Text('Poner saldo inicial'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MovementTile extends StatelessWidget {
  const _MovementTile({required this.movement, required this.onTap});

  final _Movement movement;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (:date, :income, :expense) = movement;
    final wallet = income?.wallet ?? expense!.wallet;
    return ListTile(
      leading: Icon(
        income != null
            ? Icons.payments_outlined
            : ExpenseCategory.byName(expense!.category).icon,
        color: income != null ? AppColors.income : AppColors.expense,
      ),
      title: Text(income?.title ?? expense!.description),
      subtitle: Text(
        [
          income != null ? 'Ingreso' : expense!.category,
          if (wallet.isNotEmpty) wallet,
          dayLabel(date),
        ].join(' · '),
      ),
      trailing: Text(
        income != null
            ? '+ ${formatMoney(income.amount)}'
            : '- ${formatMoney(expense!.amount)}',
        style: TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 15,
          color: income != null ? AppColors.income : null,
        ),
      ),
      onTap: onTap,
    );
  }
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.summary});

  final MonthlySummary summary;

  @override
  Widget build(BuildContext context) {
    final result = summary.monthResult;
    final tiles = [
      StatTile(
        label: 'Ingresos',
        amount: summary.totalIncome,
        icon: Icons.account_balance_wallet_outlined,
        color: AppColors.income,
      ),
      StatTile(
        label: 'Gastos',
        amount: summary.totalExpenses,
        icon: Icons.receipt_long_outlined,
        color: AppColors.expense,
      ),
      StatTile(
        label: 'Ahorraste',
        amount: summary.netSavings,
        icon: Icons.savings_outlined,
        color: AppColors.savings,
      ),
      StatTile(
        label: 'Sobró',
        amount: result,
        icon: result < 0 ? Icons.warning_amber : Icons.check_circle_outline,
        color: result < 0 ? Colors.red.shade700 : AppColors.income,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 600 ? 4 : 2;
        final width = (constraints.maxWidth - 10 * (columns - 1)) / columns;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final tile in tiles) SizedBox(width: width, child: tile),
          ],
        );
      },
    );
  }
}
