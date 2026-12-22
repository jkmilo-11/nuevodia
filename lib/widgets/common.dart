import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../utils/dates.dart';
import '../utils/error_message.dart';
import '../utils/money.dart';
import 'currency_input_formatter.dart';

/// Muestra un mensaje breve, reemplazando el anterior en lugar de ponerlo
/// en cola.
void showAppMessage(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(content: Text(message)));
}

/// Pregunta antes de una acción que no se puede deshacer.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final scheme = Theme.of(context).colorScheme;
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: scheme.error,
                  foregroundColor: scheme.onError,
                )
              : null,
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result == true;
}

/// Elimina un movimiento de una vez y ofrece deshacerlo. [restore] lo vuelve
/// a guardar tal como estaba.
Future<void> deleteWithUndo(
  BuildContext context, {
  required String message,
  required Future<void> Function() delete,
  required Future<void> Function() restore,
}) async {
  final app = AppScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  void show(SnackBar bar) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(bar);

  Future<void> undo() async {
    try {
      await restore();
      app.dataChanged();
    } catch (e) {
      show(SnackBar(content: Text('No se pudo deshacer: ${friendlyError(e)}')));
    }
  }

  try {
    await delete();
    app.dataChanged();
    show(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 6),
        // Con una acción, el aviso se quedaría hasta que lo cierren.
        persist: false,
        action: SnackBarAction(label: 'Deshacer', onPressed: undo),
      ),
    );
  } catch (e) {
    show(SnackBar(content: Text(friendlyError(e))));
  }
}

/// Limita el ancho del contenido para que se lea bien en pantallas
/// grandes (en el teléfono no cambia nada).
class ResponsiveBody extends StatelessWidget {
  const ResponsiveBody({super.key, required this.child, this.maxWidth = 760});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}

/// Lista con el ancho limitado y espacio abajo para el botón flotante.
class AppListView extends StatelessWidget {
  const AppListView({super.key, required this.children, this.onRefresh});

  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [for (final child in children) ResponsiveBody(child: child)],
    );
    if (onRefresh == null) return list;
    return RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

/// Menú de tres puntos con Editar y Eliminar.
class EditDeleteMenu extends StatelessWidget {
  const EditDeleteMenu({
    super.key,
    required this.onEdit,
    required this.onDelete,
    this.tooltip = 'Opciones',
  });

  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: tooltip,
      onSelected: (action) => action == 'edit' ? onEdit() : onDelete(),
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: 'edit',
          child: ListTile(
            leading: Icon(Icons.edit_outlined),
            title: Text('Editar'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: ListTile(
            leading: Icon(Icons.delete_outline),
            title: Text('Eliminar'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ],
    );
  }
}

/// Mensaje para cuando todavía no hay datos, con una acción opcional.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
      child: Column(
        children: [
          Icon(icon, size: 48, color: Colors.grey.shade500),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade700),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: 16),
            FilledButton.tonal(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

/// Tarjeta pequeña con un título y un monto.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.amount,
    required this.icon,
    required this.color,
  });

  final String label;
  final double amount;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: color.withValues(alpha: 0.12),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatMoney(amount),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Campo de monto con separador de miles y validación.
class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    required this.label,
    this.required = true,
    this.allowZero = false,
    this.max,
    this.maxMessage,
    this.autofocus = false,
    this.onSubmitted,
    this.textInputAction = TextInputAction.next,
    this.helperText,
  });

  final TextEditingController controller;
  final String label;
  final bool required;
  final bool allowZero;
  final double? max;
  final String? maxMessage;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction textInputAction;
  final String? helperText;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: const [CurrencyInputFormatter()],
      textInputAction: textInputAction,
      onFieldSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: label,
        prefixText: r'$ ',
        helperText: helperText,
      ),
      validator: (text) {
        final value = parseCurrencyText(text ?? '');
        if (value == null) {
          return required ? 'Escribe un valor.' : null;
        }
        if (value < 0 || (!allowZero && value == 0)) {
          return 'El valor debe ser mayor que cero.';
        }
        if (max != null && (value * 100).round() > (max! * 100).round()) {
          return maxMessage ?? 'El valor máximo es ${formatMoney(max!)}.';
        }
        return null;
      },
    );
  }
}

/// Botón que muestra una fecha y abre el calendario para cambiarla.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.firstDate,
    required this.lastDate,
  });

  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final DateTime firstDate;
  final DateTime lastDate;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: () async {
        final selected = await showDatePicker(
          context: context,
          initialDate: value.isAfter(lastDate)
              ? lastDate
              : (value.isBefore(firstDate) ? firstDate : value),
          firstDate: firstDate,
          lastDate: lastDate,
          helpText: label,
        );
        if (selected != null) onChanged(selected);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_month_outlined),
        ),
        child: Text(formatDate(value)),
      ),
    );
  }
}

/// Barra para cambiar el mes que se está viendo: ‹ Diciembre 2026 ›.
class MonthSelector extends StatelessWidget {
  const MonthSelector({
    super.key,
    required this.month,
    required this.onChanged,
  });

  final DateTime month;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final current = startOfMonth(DateTime.now());
    final canGoForward = month.isBefore(current);
    return Material(
      color: Colors.white,
      child: ResponsiveBody(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Mes anterior',
                onPressed: () =>
                    onChanged(DateTime(month.year, month.month - 1)),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: TextButton(
                  onPressed: () async {
                    final picked = await showMonthPicker(
                      context,
                      initial: month,
                      last: current,
                    );
                    if (picked != null) onChanged(picked);
                  },
                  child: Text(
                    monthLabel(month),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Mes siguiente',
                onPressed: canGoForward
                    ? () => onChanged(DateTime(month.year, month.month + 1))
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Selector de mes y año.
Future<DateTime?> showMonthPicker(
  BuildContext context, {
  required DateTime initial,
  DateTime? last,
}) {
  return showDialog<DateTime>(
    context: context,
    builder: (context) => _MonthPickerDialog(initial: initial, last: last),
  );
}

class _MonthPickerDialog extends StatefulWidget {
  const _MonthPickerDialog({required this.initial, this.last});

  final DateTime initial;
  final DateTime? last;

  @override
  State<_MonthPickerDialog> createState() => _MonthPickerDialogState();
}

class _MonthPickerDialogState extends State<_MonthPickerDialog> {
  late int _year = widget.initial.year;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final last = widget.last;
    return AlertDialog(
      title: Row(
        children: [
          IconButton(
            tooltip: 'Año anterior',
            onPressed: () => setState(() => _year--),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(child: Text('$_year', textAlign: TextAlign.center)),
          IconButton(
            tooltip: 'Año siguiente',
            onPressed: last != null && _year >= last.year
                ? null
                : () => setState(() => _year++),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      content: SizedBox(
        width: 300,
        child: GridView.count(
          shrinkWrap: true,
          crossAxisCount: 3,
          childAspectRatio: 2,
          children: [
            for (var m = 1; m <= 12; m++)
              Builder(
                builder: (context) {
                  final date = DateTime(_year, m);
                  final selected =
                      date.year == widget.initial.year &&
                      date.month == widget.initial.month;
                  final enabled = last == null || !date.isAfter(last);
                  final name = monthLabel(date).split(' ').first;
                  return Padding(
                    padding: const EdgeInsets.all(4),
                    child: selected
                        ? FilledButton(
                            onPressed: () => Navigator.pop(context, date),
                            child: Text(name.substring(0, 3)),
                          )
                        : TextButton(
                            onPressed: enabled
                                ? () => Navigator.pop(context, date)
                                : null,
                            style: TextButton.styleFrom(
                              foregroundColor: scheme.onSurface,
                            ),
                            child: Text(name.substring(0, 3)),
                          ),
                  );
                },
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}

/// Presenta un formulario como hoja inferior (o centrado en pantallas
/// grandes). Devuelve lo que el formulario entregue al cerrarse.
Future<T?> showFormSheet<T>(BuildContext context, Widget form) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => Padding(
      // Deja espacio para el teclado y, cuando está cerrado, para la barra
      // de gestos del teléfono (con el teclado abierto esa barra ya queda
      // tapada y `paddingOf` la reporta en cero).
      padding: EdgeInsets.only(
        bottom:
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: form,
      ),
    ),
  );
}
