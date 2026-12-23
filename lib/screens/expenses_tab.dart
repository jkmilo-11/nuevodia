import 'package:material_ui/material_ui.dart';

import '../models/category.dart';
import '../models/expense.dart';
import '../models/wallet.dart';
import '../services/expense_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../utils/error_message.dart';
import '../utils/text.dart';
import '../widgets/common.dart';
import '../widgets/forms/expense_form.dart';
import '../widgets/history.dart';
import '../widgets/skeleton.dart';

/// Historial de gastos del mes, por día, para corregirlos o eliminarlos.
/// Se agregan desde Inicio.
class ExpensesTab extends StatefulWidget {
  const ExpensesTab({super.key});

  @override
  State<ExpensesTab> createState() => _ExpensesTabState();
}

class _ExpensesTabState extends State<ExpensesTab>
    with ReloadOnAppChange<ExpensesTab> {
  final _search = TextEditingController();
  List<Expense>? _expenses;
  String? _error;
  String? _wallet;
  String? _category;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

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
    final userId = AppScope.read(context).currentUser.id;
    await deleteWithUndo(
      context,
      message: 'Gasto eliminado.',
      delete: () =>
          ExpenseService().deleteExpense(userId: userId, expenseId: expense.id),
      restore: () => ExpenseService().saveExpense(
        userId: userId,
        category: expense.category,
        description: expense.description,
        amount: expense.amount,
        wallet: expense.wallet,
        date: expense.date,
      ),
    );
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
          : Skeleton.list();
    }

    if (expenses.isEmpty) {
      return AppListView(
        onRefresh: reload,
        children: [
          EmptyState(
            icon: Icons.receipt_long_outlined,
            message:
                'No hay gastos en ${monthLabel(app.month).toLowerCase()}.\n'
                'Agrégalos con el botón + de Inicio.',
          ),
        ],
      );
    }

    final usedCategories = {for (final e in expenses) e.category};
    final category = usedCategories.contains(_category) ? _category : null;
    final wallets = Wallet.sorted([for (final e in expenses) e.wallet]);
    final wallet = wallets.contains(_wallet) ? _wallet : null;
    final query = normalizeText(_search.text);
    final visible = [
      for (final e in expenses)
        if ((category == null || e.category == category) &&
            (wallet == null || e.wallet == wallet) &&
            normalizeText('${e.description} ${e.category} ${e.wallet}')
                .contains(query))
          e,
    ];
    double total(Iterable<Expense> items) =>
        items.fold(0.0, (sum, e) => sum + e.amount);

    return AppListView(
      onRefresh: reload,
      children: [
        HistoryTotal(
          title: category == null ? 'Gastos del mes' : 'Gastos en $category',
          count:
              '${visible.length} ${visible.length == 1 ? 'gasto' : 'gastos'}',
          amount: total(visible),
          color: AppColors.expense,
        ),
        HistorySearch(controller: _search, label: 'Buscar gasto'),
        if (usedCategories.length > 1)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ChoiceChip(
                label: const Text('Todas'),
                selected: category == null,
                onSelected: (_) => setState(() => _category = null),
              ),
              // Primero las de la app, en su orden; luego las importadas.
              for (final name in {
                ...ExpenseCategory.names.where(usedCategories.contains),
                ...usedCategories,
              })
                ChoiceChip(
                  label: Text(name),
                  selected: category == name,
                  onSelected: (_) => setState(() => _category = name),
                ),
            ],
          ),
        WalletFilter(
          wallets: wallets,
          selected: wallet,
          onChanged: (value) => setState(() => _wallet = value),
        ),
        if (visible.isEmpty)
          const EmptyState(
            icon: Icons.search_off,
            message: 'Ningún gasto coincide con la búsqueda.',
          ),
        for (final MapEntry(key: day, value: items) in groupByDay(
          visible,
          (e) => e.date,
        ).entries) ...[
          DayHeader(day: day, total: total(items)),
          for (final expense in items)
            MovementCard(
              icon: ExpenseCategory.byName(expense.category).icon,
              title: expense.description,
              subtitle: withWallet(expense.category, expense.wallet),
              amount: expense.amount,
              menuTooltip: 'Opciones del gasto',
              onEdit: () => _edit(expense),
              onDelete: () => _delete(expense),
            ),
        ],
      ],
    );
  }
}
