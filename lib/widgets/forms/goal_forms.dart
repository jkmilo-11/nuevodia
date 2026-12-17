import 'package:material_ui/material_ui.dart';

import '../../models/savings_goal.dart';
import '../../services/savings_goal_service.dart';
import '../../state/app_state.dart';
import '../../utils/input_limits.dart';
import '../../utils/error_message.dart';
import '../../utils/money.dart';
import '../common.dart';
import '../currency_input_formatter.dart';
import 'form_shell.dart';

/// Crear o editar una meta de ahorro. Se cierra con `true` si se guardó.
class GoalForm extends StatefulWidget {
  const GoalForm({super.key, this.goal});

  final SavingsGoal? goal;

  @override
  State<GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends State<GoalForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title = TextEditingController(
    text: widget.goal?.title ?? '',
  );
  late final TextEditingController _amount = TextEditingController(
    text: widget.goal == null
        ? ''
        : formatAmountForInput(widget.goal!.targetAmount),
  );
  late DateTime _targetDate =
      widget.goal?.targetDate ?? DateTime.now().add(const Duration(days: 90));
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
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
    final service = SavingsGoalService();
    try {
      final amount = parseCurrencyText(_amount.text)!;
      final goal = widget.goal;
      if (goal == null) {
        await service.createGoal(
          userId: app.currentUser.id,
          title: _title.text,
          targetAmount: amount,
          targetDate: _targetDate,
        );
      } else {
        await service.updateGoal(
          userId: app.currentUser.id,
          goalId: goal.id,
          title: _title.text,
          targetAmount: amount,
          targetDate: _targetDate,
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
    final saved = widget.goal?.savedAmount ?? 0;
    return FormShell(
      formKey: _formKey,
      title: widget.goal == null ? 'Nueva meta de ahorro' : 'Editar meta',
      submitLabel: widget.goal == null ? 'Crear meta' : 'Guardar cambios',
      saving: _saving,
      error: _error,
      onSubmit: _submit,
      children: [
        TextFormField(
          maxLength: InputLimits.goalTitle,
          controller: _title,
          autofocus: widget.goal == null,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nombre de la meta',
            hintText: 'Ej. Viaje a Cartagena',
          ),
          validator: (text) => (text ?? '').trim().isEmpty
              ? 'Escribe el nombre de la meta.'
              : null,
        ),
        AmountField(
          controller: _amount,
          label: '¿Cuánto quieres ahorrar?',
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          helperText: saved > 0
              ? 'Ya ahorraste ${formatMoney(saved)}; no puede ser menos.'
              : null,
        ),
        DateField(
          label: 'Fecha límite',
          value: _targetDate,
          firstDate: widget.goal == null
              ? DateTime(today.year, today.month, today.day)
              : DateTime(2000),
          lastDate: DateTime(today.year + 30),
          onChanged: (date) => setState(() => _targetDate = date),
        ),
      ],
    );
  }
}

/// Registrar un aporte o un retiro de una meta.
class SavingsMovementForm extends StatefulWidget {
  const SavingsMovementForm({
    super.key,
    required this.goal,
    this.withdrawal = false,
  });

  final SavingsGoal goal;
  final bool withdrawal;

  @override
  State<SavingsMovementForm> createState() => _SavingsMovementFormState();
}

class _SavingsMovementFormState extends State<SavingsMovementForm> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _amount = TextEditingController();
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double get _limit =>
      widget.withdrawal ? widget.goal.savedAmount : widget.goal.remaining;

  Future<void> _submit() async {
    // El teclado (Enter/Listo) puede enviar aunque el botón esté desactivado.
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final app = AppScope.read(context);
    final service = SavingsGoalService();
    try {
      final amount = parseCurrencyText(_amount.text)!;
      if (widget.withdrawal) {
        await service.withdrawSavings(
          userId: app.currentUser.id,
          goalId: widget.goal.id,
          amount: amount,
          date: _date,
        );
      } else {
        await service.addSavings(
          userId: app.currentUser.id,
          goalId: widget.goal.id,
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
    final withdrawal = widget.withdrawal;
    return FormShell(
      formKey: _formKey,
      title: withdrawal
          ? 'Retirar de ${widget.goal.title}'
          : 'Ahorrar para ${widget.goal.title}',
      submitLabel: withdrawal ? 'Registrar retiro' : 'Registrar aporte',
      saving: _saving,
      error: _error,
      onSubmit: _submit,
      children: [
        Text(
          withdrawal
              ? 'Tienes ${formatMoney(_limit)} ahorrados en esta meta.'
              : 'Faltan ${formatMoney(_limit)} para completar la meta.',
        ),
        AmountField(
          controller: _amount,
          label: withdrawal ? 'Valor a retirar' : 'Valor del aporte',
          autofocus: true,
          max: _limit,
          maxMessage: withdrawal
              ? 'No puedes retirar más de ${formatMoney(_limit)}.'
              : 'Solo faltan ${formatMoney(_limit)}.',
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
        if (!withdrawal)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _amount.text = formatAmountForInput(_limit),
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Completar la meta'),
            ),
          ),
        DateField(
          label: 'Fecha',
          value: _date,
          firstDate: DateTime(2000),
          lastDate: DateTime(today.year, today.month, today.day),
          onChanged: (date) => setState(() => _date = date),
        ),
      ],
    );
  }
}
