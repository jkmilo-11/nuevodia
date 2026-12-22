import 'package:material_ui/material_ui.dart';

import '../../services/balance_service.dart';
import '../../state/app_state.dart';
import '../../utils/error_message.dart';
import '../common.dart';
import '../currency_input_formatter.dart';
import 'form_shell.dart';

/// Dinero que el usuario ya tenía al empezar a usar la app. Se cierra con
/// `true` si se guardó.
class OpeningBalanceForm extends StatefulWidget {
  const OpeningBalanceForm({super.key, required this.current});

  final double current;

  @override
  State<OpeningBalanceForm> createState() => _OpeningBalanceFormState();
}

class _OpeningBalanceFormState extends State<OpeningBalanceForm> {
  final _formKey = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: widget.current > 0 ? formatAmountForInput(widget.current) : '',
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final app = AppScope.read(context);
    try {
      await BalanceService().setOpeningBalance(
        app.currentUser.id,
        parseCurrencyText(_amount.text)!,
      );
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
    return FormShell(
      formKey: _formKey,
      title: 'Saldo inicial',
      submitLabel: 'Guardar saldo inicial',
      saving: _saving,
      error: _error,
      onSubmit: _submit,
      children: [
        const Text(
          'Es el dinero que ya tenías antes de registrar movimientos en '
          'NuevoDia. Se suma a tu saldo, pero no cuenta como ingreso.',
        ),
        AmountField(
          controller: _amount,
          label: 'Dinero que tenías',
          autofocus: true,
          allowZero: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
      ],
    );
  }
}
