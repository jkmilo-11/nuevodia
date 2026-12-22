import 'package:material_ui/material_ui.dart';

import '../../services/balance_service.dart';
import '../../state/app_state.dart';
import '../../utils/error_message.dart';
import '../common.dart';
import 'expense_form.dart';
import 'income_form.dart';
import 'opening_balance_form.dart';

/// Abre el formulario de un ingreso nuevo. Devuelve `true` si se guardó.
Future<bool> addIncome(BuildContext context) async {
  final month = AppScope.read(context).month;
  final saved = await showFormSheet<bool>(
    context,
    IncomeForm(initialDate: month),
  );
  if (saved == true && context.mounted) {
    showAppMessage(context, 'Ingreso guardado.');
  }
  return saved == true;
}

enum _FirstStep { income, opening }

/// Abre el formulario de un gasto nuevo. Un gasto sale de algún dinero: si
/// todavía no hay ingresos ni saldo inicial, primero se pide uno de los dos
/// y luego se sigue con el gasto.
Future<void> addExpense(BuildContext context) async {
  final app = AppScope.read(context);
  try {
    final balance = await BalanceService().getBalance(app.currentUser.id);
    if (!context.mounted) return;
    if (!balance.hasFunds) {
      final step = await showDialog<_FirstStep>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Primero, ¿de dónde sale el dinero?'),
          content: const Text(
            'Para registrar gastos necesitas al menos un ingreso, o decir '
            'cuánto dinero tenías al empezar.',
          ),
          actionsOverflowButtonSpacing: 4,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, _FirstStep.opening),
              child: const Text('Poner saldo inicial'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, _FirstStep.income),
              child: const Text('Registrar ingreso'),
            ),
          ],
        ),
      );
      if (step == null || !context.mounted) return;
      final ready = step == _FirstStep.income
          ? await addIncome(context)
          : await showFormSheet<bool>(
                  context,
                  const OpeningBalanceForm(current: 0),
                ) ==
                true;
      if (!ready || !context.mounted) return;
      // Un saldo inicial de cero no alcanza para empezar a gastar.
      final updated = await BalanceService().getBalance(app.currentUser.id);
      if (!updated.hasFunds || !context.mounted) return;
    }
    final saved = await showFormSheet<bool>(
      context,
      ExpenseForm(initialDate: app.month),
    );
    if (saved == true && context.mounted) {
      showAppMessage(context, 'Gasto guardado.');
    }
  } catch (e) {
    if (context.mounted) showAppMessage(context, friendlyError(e));
  }
}
