import 'package:material_ui/material_ui.dart';

import '../../models/category.dart';
import '../../models/expense.dart';
import '../../services/balance_service.dart';
import '../../services/expense_service.dart';
import '../../services/wallet_service.dart';
import '../../state/app_state.dart';
import '../../utils/dates.dart';
import '../../utils/error_message.dart';
import '../../utils/input_limits.dart';
import '../../utils/money.dart';
import '../common.dart';
import '../currency_input_formatter.dart';
import 'form_shell.dart';
import 'wallet_field.dart';

/// Crear o editar un gasto. Se cierra con `true` si se guardó.
class ExpenseForm extends StatefulWidget {
  const ExpenseForm({super.key, this.expense, this.initialDate});

  final Expense? expense;

  /// Mes que se está viendo, para proponer la fecha.
  final DateTime? initialDate;

  @override
  State<ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<ExpenseForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _description = TextEditingController(
    text: widget.expense?.description ?? '',
  );
  late final TextEditingController _amount = TextEditingController(
    text: widget.expense == null
        ? ''
        : formatAmountForInput(widget.expense!.amount),
  );
  late String _category =
      widget.expense?.category ?? ExpenseCategory.all.first.name;
  late DateTime _date =
      widget.expense?.date ?? defaultDateFor(widget.initialDate);
  late String _wallet = widget.expense?.wallet ?? '';
  bool _saving = false;
  String? _error;

  /// Avisa si el gasto deja el saldo en negativo. Se puede guardar igual:
  /// un gasto que ya se hizo es real aunque falte registrar un ingreso.
  Future<bool> _confirmOverspend(int userId, double amount) async {
    final previous = widget.expense?.amount ?? 0;
    if (amount <= previous) return true;
    final balance = await BalanceService().getBalance(userId);
    final available = balance.available + previous;
    final missing = amount - available;
    if (missing < 0.005) return true;
    if (!mounted) return false;
    return confirmAction(
      context,
      title: 'Este gasto supera tu saldo',
      message:
          'Tienes ${formatMoney(available)} y el gasto es de '
          '${formatMoney(amount)}: te faltan ${formatMoney(missing)}. Si ya '
          'lo hiciste, guárdalo y revisa si te falta registrar un ingreso.',
      confirmLabel: 'Guardar igual',
    );
  }

  @override
  void dispose() {
    _description.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // El teclado (Enter/Listo) puede enviar aunque el botón esté desactivado.
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final app = AppScope.read(context);
    final service = ExpenseService();
    try {
      final amount = parseCurrencyText(_amount.text)!;
      if (!await _confirmOverspend(app.currentUser.id, amount)) return;
      final expense = widget.expense;
      if (expense == null) {
        await service.saveExpense(
          userId: app.currentUser.id,
          category: _category,
          wallet: _wallet,
          description: _description.text,
          amount: amount,
          date: _date,
        );
        WalletService.remember(app.currentUser.id, _wallet);
      } else {
        await service.updateExpense(
          userId: app.currentUser.id,
          expenseId: expense.id,
          category: _category,
          wallet: _wallet,
          description: _description.text,
          amount: amount,
          date: _date,
        );
      }
      app.dataChanged();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final categories = ExpenseCategory.names;
    return FormShell(
      formKey: _formKey,
      title: widget.expense == null ? 'Nuevo gasto' : 'Editar gasto',
      submitLabel: widget.expense == null ? 'Guardar gasto' : 'Guardar cambios',
      saving: _saving,
      error: _error,
      onSubmit: _submit,
      children: [
        AmountField(
          controller: _amount,
          label: 'Valor',
          autofocus: widget.expense == null,
        ),
        TextFormField(
          maxLength: InputLimits.description,
          controller: _description,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.sentences,
          onFieldSubmitted: (_) => _submit(),
          decoration: const InputDecoration(
            labelText: 'Descripción',
            hintText: 'Ej. Mercado de la semana',
          ),
          validator: (text) =>
              (text ?? '').trim().isEmpty ? 'Escribe en qué gastaste.' : null,
        ),
        DropdownButtonFormField<String>(
          initialValue: categories.contains(_category) ? _category : 'Otros',
          decoration: const InputDecoration(labelText: 'Categoría'),
          items: [
            for (final category in ExpenseCategory.all)
              DropdownMenuItem(
                value: category.name,
                child: Row(
                  children: [
                    Icon(category.icon, size: 20),
                    const SizedBox(width: 10),
                    Text(category.name),
                  ],
                ),
              ),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _category = value);
          },
        ),
        WalletField(
          label: '¿Con qué pagaste?',
          initialValue: widget.expense?.wallet,
          onChanged: (wallet) => _wallet = wallet,
        ),
        DateField(
          label: 'Fecha del gasto',
          value: _date,
          firstDate: DateTime(2000),
          lastDate: DateTime(today.year, today.month, today.day),
          onChanged: (date) => setState(() => _date = date),
        ),
      ],
    );
  }
}
