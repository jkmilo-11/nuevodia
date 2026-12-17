import 'package:material_ui/material_ui.dart';

import '../models/category.dart';
import '../models/expense.dart';
import '../services/expense_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../utils/error_message.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/forms/expense_form.dart';

/// Gastos del mes seleccionado, con filtro por categoría.
class ExpensesTab extends StatefulWidget {
  const ExpensesTab({super.key});

  @override
  State<ExpensesTab> createState() => _ExpensesTabState();
}

class _ExpensesTabState extends State<ExpensesTab>
    with ReloadOnAppChange<ExpensesTab> {
  List<Expense>? _expenses;
  String? _error;
  String? _category;

  @override
  Future<void> reload() async {
    final app = AppScope.read(context);
    final key = loadKey;
    try {
      final expenses = await ExpenseService().getExpenses(
        app.currentUser.id,
        app.month,
      );
      if (!mounted || key != loadKey) return;
      setState(() {
        _expenses = expenses;
        _error = null;
      });
    } catch (e) {
      if (mounted && key == loadKey) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _edit(Expense expense) async {
    final saved = await showFormSheet<bool>(
      context,
      ExpenseForm(expense: expense),
    );
    if (saved == true && mounted) showAppMessage(context, 'Gasto actualizado.');
  }

  Future<void> _delete(Expense expense) async {
    final ok = await confirmAction(
      context,
      title: 'Eliminar gasto',
      message:
          '¿Eliminar "${expense.description}" por ${formatMoney(expense.amount)}? '
          'Esta acción no se puede deshacer.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final app = AppScope.read(context);
    try {
      await ExpenseService().deleteExpense(
        userId: app.currentUser.id,
        expenseId: expense.id,
      );
      app.dataChanged();
      if (mounted) showAppMessage(context, 'Gasto eliminado.');
    } catch (e) {
      if (mounted) showAppMessage(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final expenses = _expenses;
    if (expenses == null) {
      return _error != null
          ? EmptyState(
              icon: Icons.error_outline,
              message: 'No se pudieron cargar los gastos: $_error',
              actionLabel: 'Reintentar',
              onAction: reload,
            )
          : const Center(child: CircularProgressIndicator());
    }

    final usedCategories = {for (final e in expenses) e.category};
    final category = usedCategories.contains(_category) ? _category : null;
    final visible = category == null
        ? expenses
        : expenses.where((e) => e.category == category).toList();
    final total = visible.fold(0.0, (sum, e) => sum + e.amount);

    if (expenses.isEmpty) {
      return AppListView(
        onRefresh: reload,
        children: [
          EmptyState(
            icon: Icons.receipt_long_outlined,
            message:
                'No hay gastos en ${monthLabel(app.month).toLowerCase()}.\n'
                'Usa el botón "Gasto" para registrar el primero.',
          ),
        ],
      );
    }

    return AppListView(
      onRefresh: reload,
      children: [
        Card(
          child: ListTile(
            title: Text(
              category == null ? 'Total del mes' : 'Total en $category',
            ),
            subtitle: Text(
              '${visible.length} ${visible.length == 1 ? 'gasto' : 'gastos'}',
            ),
            trailing: Text(
              formatMoney(total),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.expense,
              ),
            ),
          ),
        ),
        if (usedCategories.length > 1)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                ChoiceChip(
                  label: const Text('Todas'),
                  selected: category == null,
                  onSelected: (_) => setState(() => _category = null),
                ),
                for (final name in ExpenseCategory.names)
                  if (usedCategories.contains(name))
                    ChoiceChip(
                      label: Text(name),
                      selected: category == name,
                      onSelected: (_) => setState(() => _category = name),
                    ),
                for (final name in usedCategories)
                  if (!ExpenseCategory.names.contains(name))
                    ChoiceChip(
                      label: Text(name),
                      selected: category == name,
                      onSelected: (_) => setState(() => _category = name),
                    ),
              ],
            ),
          ),
        for (final expense in visible)
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: AppColors.brandLight,
                child: Icon(
                  ExpenseCategory.byName(expense.category).icon,
                  color: AppColors.brand,
                ),
              ),
              title: Text(expense.description),
              subtitle: Text(
                '${expense.category} · ${formatDate(expense.date)}',
              ),
              onTap: () => _edit(expense),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatMoney(expense.amount),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  EditDeleteMenu(
                    tooltip: 'Opciones del gasto',
                    onEdit: () => _edit(expense),
                    onDelete: () => _delete(expense),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
