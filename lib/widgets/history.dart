import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../utils/money.dart';
import 'common.dart';

/// Piezas comunes de los historiales de gastos y de ingresos.

/// Agrupa [items], ya ordenados del más reciente al más antiguo, por día.
Map<DateTime, List<T>> groupByDay<T>(
  Iterable<T> items,
  DateTime Function(T) dateOf,
) {
  final groups = <DateTime, List<T>>{};
  for (final item in items) {
    final date = dateOf(item);
    groups
        .putIfAbsent(DateTime(date.year, date.month, date.day), () => [])
        .add(item);
  }
  return groups;
}

/// Tarjeta con el total de lo que se está viendo.
class HistoryTotal extends StatelessWidget {
  const HistoryTotal({
    super.key,
    required this.title,
    required this.count,
    required this.amount,
    required this.color,
  });

  final String title;
  final String count;
  final double amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        title: Text(title),
        subtitle: Text(count),
        trailing: Text(
          formatMoney(amount),
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ),
    );
  }
}

/// Buscador por descripción.
class HistorySearch extends StatelessWidget {
  const HistorySearch({
    super.key,
    required this.controller,
    required this.label,
  });

  final TextEditingController controller;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ValueListenableBuilder(
        valueListenable: controller,
        builder: (context, value, _) => TextField(
          controller: controller,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: const Icon(Icons.search),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Borrar búsqueda',
                    onPressed: controller.clear,
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
      ),
    );
  }
}

/// "Hoy", "Ayer"... con el total de ese día.
class DayHeader extends StatelessWidget {
  const DayHeader({super.key, required this.day, required this.total});

  final DateTime day;
  final double total;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Colors.grey.shade800,
      fontWeight: FontWeight.w600,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
      child: Row(
        children: [
          Expanded(child: Text(dayLabel(day), style: style)),
          Text(formatMoney(total), style: style),
        ],
      ),
    );
  }
}

/// Fila de un gasto o ingreso, que se toca para editarla.
class MovementCard extends StatelessWidget {
  const MovementCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.menuTooltip,
    required this.onEdit,
    required this.onDelete,
    this.amountColor,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final double amount;
  final Color? amountColor;
  final String menuTooltip;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppColors.brandLight,
          child: Icon(icon, color: AppColors.brand),
        ),
        title: Text(title),
        subtitle: Text(subtitle),
        onTap: onEdit,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formatMoney(amount),
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 15,
                color: amountColor,
              ),
            ),
            EditDeleteMenu(
              tooltip: menuTooltip,
              onEdit: onEdit,
              onDelete: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
