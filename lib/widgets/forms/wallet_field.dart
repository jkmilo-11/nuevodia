import 'package:material_ui/material_ui.dart';

import '../../models/wallet.dart';
import '../../services/wallet_service.dart';
import '../../state/app_state.dart';
import '../../utils/input_limits.dart';

/// Elige el tipo de dinero de un movimiento. En uno nuevo propone el último
/// que se usó.
class WalletField extends StatefulWidget {
  const WalletField({
    super.key,
    required this.label,
    required this.initialValue,
    required this.onChanged,
  });

  final String label;

  /// Tipo del movimiento que se edita, o `null` si es nuevo.
  final String? initialValue;
  final ValueChanged<String> onChanged;

  @override
  State<WalletField> createState() => _WalletFieldState();
}

class _WalletFieldState extends State<WalletField> {
  final _field = GlobalKey<FormFieldState<String>>();
  final _other = TextEditingController();

  /// Otros bancos que el usuario ya ha escrito.
  List<String> _custom = [];
  bool _writing = false;
  bool _touched = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialValue ?? '';
    if (initial.isNotEmpty && !Wallet.common.contains(initial)) {
      _custom = [initial];
    }
    _loadUsed();
  }

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  Future<void> _loadUsed() async {
    final userId = AppScope.read(context).currentUser.id;
    final List<String> used;
    try {
      used = await WalletService().getUsed(userId);
    } catch (_) {
      // Solo son sugerencias: se puede elegir o escribir igual.
      return;
    }
    if (!mounted) return;
    setState(() {
      _custom = Wallet.sorted([..._custom, ...used])
          .where((name) => !Wallet.common.contains(name))
          .toList();
    });
    if (widget.initialValue == null && !_touched && used.isNotEmpty) {
      _set(used.first);
    }
  }

  void _set(String value) {
    _field.currentState?.didChange(value);
    widget.onChanged(value);
  }

  void _choose(String value) {
    _touched = true;
    setState(() => _writing = false);
    _set(value);
  }

  void _write() {
    _touched = true;
    setState(() => _writing = true);
    _set(Wallet.canonical(_other.text, _custom));
  }

  String? _validate(String? value) {
    if (_writing && (value ?? '').isEmpty) return 'Escribe cuál banco.';
    // Los movimientos antiguos pueden seguir sin indicarlo.
    if ((value ?? '').isEmpty && (widget.initialValue ?? '-').isNotEmpty) {
      return 'Elige el tipo de dinero.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      key: _field,
      initialValue: widget.initialValue ?? '',
      validator: _validate,
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.label, style: TextStyle(color: Colors.grey.shade800)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final name in [...Wallet.common, ..._custom])
                ChoiceChip(
                  label: Text(name),
                  selected: !_writing && field.value == name,
                  onSelected: (_) => _choose(name),
                ),
              ChoiceChip(
                label: const Text('Otro banco'),
                selected: _writing,
                onSelected: (_) => _write(),
              ),
            ],
          ),
          if (_writing)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextField(
                controller: _other,
                autofocus: true,
                maxLength: InputLimits.wallet,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                onChanged: (text) => _set(Wallet.canonical(text, _custom)),
                decoration: const InputDecoration(
                  labelText: '¿Cuál banco?',
                  hintText: 'Ej. Davivienda',
                ),
              ),
            ),
          if (field.errorText case final error?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                error,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
