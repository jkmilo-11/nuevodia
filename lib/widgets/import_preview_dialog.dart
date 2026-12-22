import 'package:material_ui/material_ui.dart';

import '../services/data_import_service.dart';

/// Muestra lo que se va a agregar antes de importar un respaldo. Se cierra
/// con `true` si se acepta.
class ImportPreviewDialog extends StatelessWidget {
  const ImportPreviewDialog({super.key, required this.plan});

  final ImportPlan plan;

  static String _count(int n, String one, String many) =>
      '$n ${n == 1 ? one : many}';

  @override
  Widget build(BuildContext context) {
    const shownProblems = 5;
    final lines = [
      if (plan.hasOpening) 'Saldo inicial',
      if (plan.incomes > 0) _count(plan.incomes, 'ingreso', 'ingresos'),
      if (plan.expenses > 0) _count(plan.expenses, 'gasto', 'gastos'),
      if (plan.goals > 0)
        _count(plan.goals, 'meta de ahorro', 'metas de ahorro'),
      if (plan.goalMovements > 0)
        _count(
          plan.goalMovements,
          'movimiento de metas',
          'movimientos de metas',
        ),
    ];
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      scrollable: true,
      title: Text(plan.isEmpty ? 'No hay nada nuevo' : 'Se va a agregar'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                line,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          if (plan.duplicates > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                plan.duplicates == 1
                    ? '1 fila ya está en tu cuenta y no se repite.'
                    : '${plan.duplicates} filas ya están en tu cuenta y no se '
                          'repiten.',
              ),
            ),
          if (plan.problems.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              plan.problems.length == 1
                  ? '1 fila no se pudo leer y no se importa:'
                  : '${plan.problems.length} filas no se pudieron leer y no se '
                        'importan:',
              style: TextStyle(color: scheme.error),
            ),
            for (final problem in plan.problems.take(shownProblems))
              Text(problem),
            if (plan.problems.length > shownProblems)
              Text('y ${plan.problems.length - shownProblems} más.'),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(plan.isEmpty ? 'Cerrar' : 'Cancelar'),
        ),
        if (!plan.isEmpty)
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Importar'),
          ),
      ],
    );
  }
}
