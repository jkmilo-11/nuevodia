import 'package:material_ui/material_ui.dart';

import '../models/category.dart';
import '../models/expense.dart';
import '../models/monthly_summary.dart';
import '../services/expense_service.dart';
import '../services/summary_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../utils/error_message.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/financial_charts.dart';
import '../widgets/forms/expense_form.dart';
import 'home_shell.dart';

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
  List<Expense> _recent = const [];
  String? _error;

  @override
  Future<void> reload() async {
    final app = AppScope.read(context);
    final key = loadKey;
    try {
      final results = await Future.wait([
        SummaryService().getMonthlySummary(app.currentUser.id, app.month),
        ExpenseService().getExpenses(app.currentUser.id, app.month),
      ]);
      if (!mounted || key != loadKey) return;
      setState(() {
        _summary = results[0] as MonthlySummary;
        _recent = (results[1] as List<Expense>).take(5).toList();
        _error = null;
      });
    } catch (e) {
      if (mounted && key == loadKey) setState(() => _error = friendlyError(e));
    }
  }

  /// Tocar un gasto reciente lo abre para corregirlo, igual que en Gastos.
  Future<void> _editExpense(Expense expense) async {
    final saved = await showFormSheet<bool>(
      context,
      ExpenseForm(expense: expense),
    );
    if (saved == true && mounted) showAppMessage(context, 'Gasto actualizado.');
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
      return const Center(child: CircularProgressIndicator());
    }

    final wide = MediaQuery.sizeOf(context).width >= HomeShell.wideLayoutWidth;
    final charts = [
      IncomeExpenseChart(summary: summary),
      ExpensesByCategoryChart(summary: summary),
    ];

    return AppListView(
      onRefresh: reload,
      children: [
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
        _StatGrid(summary: summary),
        const SizedBox(height: 16),
        if (summary.netIncome == 0 && summary.totalExpenses == 0)
          Card(
            child: ListTile(
              leading: const Icon(Icons.lightbulb_outline),
              title: const Text('Empieza registrando tus ingresos del mes'),
              subtitle: const Text(
                'Con ellos calculamos tu presupuesto y lo que te queda '
                'disponible.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => widget.onNavigate(2),
            ),
          ),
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
        Row(
          children: [
            const Expanded(
              child: Text(
                'Últimos gastos',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            TextButton(
              onPressed: () => widget.onNavigate(1),
              child: const Text('Ver todos'),
            ),
          ],
        ),
        if (_recent.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('Todavía no hay gastos este mes.'),
          )
        else
          Card(
            child: Column(
              children: [
                for (final expense in _recent)
                  ListTile(
                    leading: Icon(
                      ExpenseCategory.byName(expense.category).icon,
                      color: AppColors.brand,
                    ),
                    title: Text(expense.description),
                    subtitle: Text(
                      '${expense.category} · ${formatDate(expense.date)}',
                    ),
                    trailing: Text(
                      formatMoney(expense.amount),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    onTap: () => _editExpense(expense),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.summary});

  final MonthlySummary summary;

  @override
  Widget build(BuildContext context) {
    final available = summary.availableMoney;
    final tiles = [
      StatTile(
        label: 'Ingresos netos',
        amount: summary.netIncome,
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
        label: 'Ahorrado este mes',
        amount: summary.netSavings,
        icon: Icons.savings_outlined,
        color: AppColors.savings,
      ),
      StatTile(
        label: 'Disponible',
        amount: available,
        icon: available < 0 ? Icons.warning_amber : Icons.check_circle_outline,
        color: available < 0 ? Colors.red.shade700 : AppColors.income,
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
