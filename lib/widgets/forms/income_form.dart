import 'package:material_ui/material_ui.dart';

import '../../models/income.dart';
import '../../services/income_service.dart';
import '../../state/app_state.dart';
import '../../utils/input_limits.dart';
import '../../utils/dates.dart';
import '../../utils/error_message.dart';
import '../../utils/money.dart';
import '../common.dart';
import '../currency_input_formatter.dart';
import 'form_shell.dart';

/// Crear o editar un ingreso. Se cierra con `true` si se guardó.
class IncomeForm extends StatefulWidget {
  const IncomeForm({super.key, this.income, required this.initialMonth});

  final Income? income;
  final DateTime initialMonth;

  @override
  State<IncomeForm> createState() => _IncomeFormState();
}

class _IncomeFormState extends State<IncomeForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _description = TextEditingController(
    text: widget.income?.description ?? '',
  );
  late final TextEditingController _gross = TextEditingController(
    text: widget.income == null
        ? ''
        : formatAmountForInput(widget.income!.grossIncome),
  );
  late final TextEditingController _deductions = TextEditingController(
    text: widget.income == null || widget.income!.deductions == 0
        ? ''
        : formatAmountForInput(widget.income!.deductions),
  );
  late DateTime _month = widget.income == null
      ? startOfMonth(widget.initialMonth)
      : parseMonthKey(widget.income!.month);
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _gross.addListener(_refresh);
    _deductions.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _description.dispose();
    _gross.dispose();
    _deductions.dispose();
    super.dispose();
  }

  double get _grossValue => parseCurrencyText(_gross.text) ?? 0;
  double get _deductionsValue => parseCurrencyText(_deductions.text) ?? 0;

  Future<void> _submit() async {
    // El teclado (Enter/Listo) puede enviar aunque el botón esté desactivado,
    // y la consulta de abajo deja un momento en que un doble toque
    // guardaría el ingreso dos veces.
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    final app = AppScope.read(context);
    final service = IncomeService();
    final month = monthKey(_month);
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      // Si el mes ya tiene ingresos, se confirma que este es uno adicional.
      if (widget.income == null) {
        final existing = await service.getMonthNetTotal(
          app.currentUser.id,
          month,
        );
        if (!mounted) return;
        if (existing > 0) {
          final confirmed = await confirmAction(
            context,
            title: 'Este mes ya tiene ingresos',
            message:
                'Ya registraste ${formatMoney(existing)} netos en '
                '${monthLabel(_month)}. Este ingreso se sumará como uno '
                'adicional; el anterior no cambia.',
            confirmLabel: 'Agregar ingreso',
          );
          if (!confirmed || !mounted) return;
        }
      }

      final income = widget.income;
      if (income == null) {
        await service.saveIncome(
          userId: app.currentUser.id,
          month: month,
          description: _description.text,
          grossIncome: _grossValue,
          deductions: _deductionsValue,
        );
      } else {
        await service.updateIncome(
          userId: app.currentUser.id,
          incomeId: income.id,
          month: month,
          description: _description.text,
          grossIncome: _grossValue,
          deductions: _deductionsValue,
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
    final net = _grossValue - _deductionsValue;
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
        InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: () async {
            final picked = await showMonthPicker(context, initial: _month);
            if (picked != null) setState(() => _month = picked);
          },
          child: InputDecorator(
            decoration: const InputDecoration(
              labelText: 'Mes',
              suffixIcon: Icon(Icons.calendar_month_outlined),
            ),
            child: Text(monthLabel(_month)),
          ),
        ),
        TextFormField(
          maxLength: InputLimits.description,
          controller: _description,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Descripción (opcional)',
            hintText: 'Ej. Salario, trabajo extra',
          ),
        ),
        AmountField(controller: _gross, label: 'Ingreso bruto'),
        AmountField(
          controller: _deductions,
          label: 'Deducciones (opcional)',
          helperText: 'Salud, pensión, retención…',
          required: false,
          allowZero: true,
          max: _grossValue > 0 ? _grossValue : null,
          maxMessage: 'Las deducciones no pueden superar el ingreso bruto.',
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
        if (_grossValue > 0)
          Text(
            'Ingreso neto: ${formatMoney(net < 0 ? 0 : net)}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
      ],
    );
  }
}
