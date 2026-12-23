import 'package:material_ui/material_ui.dart';

import '../models/income.dart';
import '../models/wallet.dart';
import '../services/income_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../utils/error_message.dart';
import '../utils/text.dart';
import '../widgets/common.dart';
import '../widgets/forms/income_form.dart';
import '../widgets/history.dart';
import '../widgets/skeleton.dart';

/// Historial de ingresos del mes, por día, para corregirlos o eliminarlos.
/// Se agregan desde Inicio.
class IncomeTab extends StatefulWidget {
  const IncomeTab({super.key});

  @override
  State<IncomeTab> createState() => _IncomeTabState();
}

class _IncomeTabState extends State<IncomeTab>
    with ReloadOnAppChange<IncomeTab> {
  final _search = TextEditingController();
  List<Income>? _incomes;
  String? _error;
  String? _wallet;
  IncomeType? _type;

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
      final incomes = await IncomeService().getIncomes(
        app.currentUser.id,
        month: app.month,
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
      IncomeForm(income: income),
    );
    if (saved == true && mounted) {
      showAppMessage(context, 'Ingreso actualizado.');
    }
  }

  Future<void> _delete(Income income) async {
    final userId = AppScope.read(context).currentUser.id;
    await deleteWithUndo(
      context,
      message: 'Ingreso eliminado.',
      delete: () =>
          IncomeService().deleteIncome(userId: userId, incomeId: income.id),
      restore: () => IncomeService().saveIncome(
        userId: userId,
        date: income.date,
        type: income.type,
        description: income.description,
        amount: income.amount,
        wallet: income.wallet,
      ),
    );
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
          : Skeleton.list();
    }

    if (incomes.isEmpty) {
      return AppListView(
        onRefresh: reload,
        children: [
          EmptyState(
            icon: Icons.account_balance_wallet_outlined,
            message:
                'No hay ingresos en ${monthLabel(app.month).toLowerCase()}.\n'
                'Agrégalos con el botón + de Inicio.',
          ),
        ],
      );
    }

    final usedTypes = {for (final i in incomes) i.type};
    final type = usedTypes.contains(_type) ? _type : null;
    final wallets = Wallet.sorted([for (final i in incomes) i.wallet]);
    final wallet = wallets.contains(_wallet) ? _wallet : null;
    final query = normalizeText(_search.text);
    final visible = [
      for (final i in incomes)
        if ((type == null || i.type == type) &&
            (wallet == null || i.wallet == wallet) &&
            normalizeText('${i.title} ${i.wallet}').contains(query))
          i,
    ];
    double total(Iterable<Income> items) =>
        items.fold(0.0, (sum, i) => sum + i.amount);

    return AppListView(
      onRefresh: reload,
      children: [
        HistoryTotal(
          title: type == null
              ? 'Ingresos del mes'
              : 'Ingresos ${type.label.toLowerCase()}s',
          count:
              '${visible.length} ${visible.length == 1 ? 'ingreso' : 'ingresos'}',
          amount: total(visible),
          color: AppColors.income,
        ),
        HistorySearch(controller: _search, label: 'Buscar ingreso'),
        if (usedTypes.length > 1)
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Todos'),
                selected: type == null,
                onSelected: (_) => setState(() => _type = null),
              ),
              for (final value in IncomeType.values)
                ChoiceChip(
                  label: Text('${value.label}s'),
                  selected: type == value,
                  onSelected: (_) => setState(() => _type = value),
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
            message: 'Ningún ingreso coincide con la búsqueda.',
          ),
        for (final MapEntry(key: day, value: items) in groupByDay(
          visible,
          (i) => i.date,
        ).entries) ...[
          DayHeader(day: day, total: total(items)),
          for (final income in items)
            MovementCard(
              icon: Icons.payments_outlined,
              title: income.title,
              subtitle: withWallet(
                'Ingreso ${income.type.label.toLowerCase()}',
                income.wallet,
              ),
              amount: income.amount,
              amountColor: AppColors.income,
              menuTooltip: 'Opciones del ingreso',
              onEdit: () => _edit(income),
              onDelete: () => _delete(income),
            ),
        ],
      ],
    );
  }
}
