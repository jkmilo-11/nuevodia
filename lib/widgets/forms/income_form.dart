import 'package:material_ui/material_ui.dart';

import '../../models/income.dart';
import '../../services/income_service.dart';
import '../../services/wallet_service.dart';
import '../../state/app_state.dart';
import '../../utils/dates.dart';
import '../../utils/error_message.dart';
import '../../utils/input_limits.dart';
import '../common.dart';
import '../currency_input_formatter.dart';
import 'form_shell.dart';
import 'wallet_field.dart';

/// Crear o editar un ingreso. Se cierra con `true` si se guardó.
class IncomeForm extends StatefulWidget {
  const IncomeForm({super.key, this.income, this.initialDate});

  final Income? income;

  /// Mes que se está viendo, para proponer la fecha.
  final DateTime? initialDate;

  @override
  State<IncomeForm> createState() => _IncomeFormState();
}

class _IncomeFormState extends State<IncomeForm> {
  final _formKey = GlobalKey<FormState>();
  late final _description = TextEditingController(
    text: widget.income?.description ?? '',
  );
  late final _amount = TextEditingController(
    text: widget.income == null
        ? ''
        : formatAmountForInput(widget.income!.amount),
  );
  late IncomeType _type = widget.income?.type ?? IncomeType.active;
  late DateTime _date =
      widget.income?.date ?? defaultDateFor(widget.initialDate);
  late String _wallet = widget.income?.wallet ?? '';
  bool _saving = false;
  String? _error;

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
    final app = AppScope.read(context);
    final service = IncomeService();
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final amount = parseCurrencyText(_amount.text)!;
      final income = widget.income;
      if (income == null) {
        await service.saveIncome(
          userId: app.currentUser.id,
          date: _date,
          type: _type,
          wallet: _wallet,
          description: _description.text,
          amount: amount,
        );
        WalletService.remember(app.currentUser.id, _wallet);
      } else {
        await service.updateIncome(
          userId: app.currentUser.id,
          incomeId: income.id,
          date: _date,
          type: _type,
          wallet: _wallet,
          description: _description.text,
          amount: amount,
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
    return FormShell(
      formKey: _formKey,
      title: widget.income == null ? 'Nuevo ingreso' : 'Editar ingreso',
      submitLabel: widget.income == null
          ? 'Guardar ingreso'
          : 'Guardar cambios',
      saving: _saving,
      error: _error,
      onSubmit: _submit,
      children: [
        AmountField(
          controller: _amount,
          label: 'Valor',
          autofocus: widget.income == null,
        ),
        SegmentedButton<IncomeType>(
          segments: [
            for (final type in IncomeType.values)
              ButtonSegment(value: type, label: Text(type.label)),
          ],
          selected: {_type},
          onSelectionChanged: (selection) =>
              setState(() => _type = selection.single),
        ),
        Text(
          _type.explanation,
          style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
        ),
        WalletField(
          label: '¿Dónde lo recibiste?',
          initialValue: widget.income?.wallet,
          onChanged: (wallet) => _wallet = wallet,
        ),
        TextFormField(
          maxLength: InputLimits.description,
          controller: _description,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.sentences,
          onFieldSubmitted: (_) => _submit(),
          decoration: const InputDecoration(
            labelText: 'Descripción (opcional)',
            hintText: 'Ej. Venta del día',
          ),
        ),
        DateField(
          label: 'Fecha del ingreso',
          value: _date,
          firstDate: DateTime(2000),
          lastDate: DateTime(today.year, today.month, today.day),
          onChanged: (date) => setState(() => _date = date),
        ),
      ],
    );
  }
}
