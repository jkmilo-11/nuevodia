import 'package:material_ui/material_ui.dart';

import '../models/income.dart';
import '../services/income_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../utils/error_message.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/forms/income_form.dart';

/// Ingresos del mes seleccionado (puede haber varios: salario, extras...).
class IncomeTab extends StatefulWidget {
  const IncomeTab({super.key});

  @override
  State<IncomeTab> createState() => _IncomeTabState();
}

class _IncomeTabState extends State<IncomeTab>
    with ReloadOnAppChange<IncomeTab> {
  List<Income>? _incomes;
  String? _error;

  @override
  Future<void> reload() async {
    final app = AppScope.read(context);
    final key = loadKey;
    try {
      final incomes = await IncomeService().getIncomes(
        app.currentUser.id,
        month: monthKey(app.month),
      );
      if (!mounted || key != loadKey) return;
      setState(() {
        _incomes = incomes;
        _error = null;
      });
    } catch (e) {
      if (mounted && key == loadKey) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _edit(Income income) async {
    final saved = await showFormSheet<bool>(
      context,
      IncomeForm(income: income, initialMonth: parseMonthKey(income.month)),
    );
    if (saved == true && mounted) {
      showAppMessage(context, 'Ingreso actualizado.');
    }
  }

  Future<void> _delete(Income income) async {
    final name = income.description.isEmpty
        ? 'el ingreso de ${monthLabelFromKey(income.month).toLowerCase()}'
        : '"${income.description}"';
    final ok = await confirmAction(
      context,
      title: 'Eliminar ingreso',
      message:
          '¿Eliminar $name por ${formatMoney(income.netIncome)}? '
          'Esta acción no se puede deshacer.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final app = AppScope.read(context);
    try {
      await IncomeService().deleteIncome(
        userId: app.currentUser.id,
        incomeId: income.id,
      );
      app.dataChanged();
      if (mounted) showAppMessage(context, 'Ingreso eliminado.');
    } catch (e) {
      if (mounted) showAppMessage(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final incomes = _incomes;
    if (incomes == null) {
      return _error != null
          ? EmptyState(
              icon: Icons.error_outline,
              message: 'No se pudieron cargar los ingresos: $_error',
              actionLabel: 'Reintentar',
              onAction: reload,
            )
          : const Center(child: CircularProgressIndicator());
    }

    if (incomes.isEmpty) {
      return AppListView(
        onRefresh: reload,
        children: [
          EmptyState(
            icon: Icons.account_balance_wallet_outlined,
            message:
                'No hay ingresos en ${monthLabel(app.month).toLowerCase()}.\n'
                'Usa el botón "Ingreso" para registrar tu salario u otros '
                'ingresos.',
          ),
        ],
      );
    }

    final gross = incomes.fold(0.0, (sum, i) => sum + i.grossIncome);
    final deductions = incomes.fold(0.0, (sum, i) => sum + i.deductions);
    final net = incomes.fold(0.0, (sum, i) => sum + i.netIncome);

    return AppListView(
      onRefresh: reload,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _TotalRow('Ingresos brutos', gross),
                _TotalRow('Deducciones', -deductions),
                const Divider(),
                _TotalRow('Ingreso neto del mes', net, bold: true),
              ],
            ),
          ),
        ),
        for (final income in incomes)
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppColors.brandLight,
                child: Icon(Icons.payments_outlined, color: AppColors.brand),
              ),
              title: Text(
                income.description.isEmpty ? 'Ingreso' : income.description,
              ),
              subtitle: Text(
                'Bruto ${formatMoney(income.grossIncome)}'
                '${income.deductions > 0 ? ' · Deducciones ${formatMoney(income.deductions)}' : ''}',
              ),
              onTap: () => _edit(income),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatMoney(income.netIncome),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: AppColors.income,
                    ),
                  ),
                  EditDeleteMenu(
                    tooltip: 'Opciones del ingreso',
                    onEdit: () => _edit(income),
                    onDelete: () => _delete(income),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow(this.label, this.amount, {this.bold = false});

  final String label;
  final double amount;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: bold ? 17 : 15,
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(formatMoney(amount), style: style),
        ],
      ),
    );
  }
}
