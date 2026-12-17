import 'package:material_ui/material_ui.dart';

import '../models/savings_goal.dart';
import '../services/savings_goal_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../utils/error_message.dart';
import '../utils/money.dart';
import '../widgets/common.dart';
import '../widgets/forms/goal_forms.dart';

/// Lista de metas de ahorro con su progreso.
class GoalsTab extends StatefulWidget {
  const GoalsTab({super.key});

  @override
  State<GoalsTab> createState() => _GoalsTabState();
}

class _GoalsTabState extends State<GoalsTab> with ReloadOnAppChange<GoalsTab> {
  List<SavingsGoal>? _goals;
  String? _error;

  @override
  Future<void> reload() async {
    final app = AppScope.read(context);
    final key = loadKey;
    try {
      final goals = await SavingsGoalService().getGoals(app.currentUser.id);
      if (!mounted || key != loadKey) return;
      setState(() {
        _goals = goals;
        _error = null;
      });
    } catch (e) {
      if (mounted && key == loadKey) setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final goals = _goals;
    if (goals == null) {
      return _error != null
          ? EmptyState(
              icon: Icons.error_outline,
              message: 'No se pudieron cargar las metas: $_error',
              actionLabel: 'Reintentar',
              onAction: reload,
            )
          : const Center(child: CircularProgressIndicator());
    }
    if (goals.isEmpty) {
      return AppListView(
        onRefresh: reload,
        children: const [
          EmptyState(
            icon: Icons.savings_outlined,
            message:
                'Todavía no tienes metas de ahorro.\n'
                'Crea una con el botón "Meta": por ejemplo, un fondo de '
                'emergencia o unas vacaciones.',
          ),
        ],
      );
    }

    final active = goals.where((g) => !g.isCompleted).toList();
    final completed = goals.where((g) => g.isCompleted).toList();
    return AppListView(
      onRefresh: reload,
      children: [
        for (final goal in active) GoalCard(goal: goal),
        if (completed.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 16, 4, 8),
            child: Text(
              'Metas cumplidas',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          for (final goal in completed) GoalCard(goal: goal),
        ],
      ],
    );
  }
}

/// Tarjeta de una meta: progreso, lo que falta y la fecha objetivo.
class GoalCard extends StatelessWidget {
  const GoalCard({super.key, required this.goal, this.opensDetail = true});

  final SavingsGoal goal;

  /// Si tocar la tarjeta abre el detalle (no en el propio detalle).
  final bool opensDetail;

  @override
  Widget build(BuildContext context) {
    final percent = (goal.progress * 100).floor();
    final daysLeft = goal.targetDate
        .difference(DateUtils.dateOnly(DateTime.now()))
        .inDays;
    final String when;
    if (goal.isCompleted) {
      when = '¡Meta cumplida!';
    } else if (daysLeft < 0) {
      when = 'La fecha objetivo (${formatDate(goal.targetDate)}) ya pasó';
    } else if (daysLeft == 0) {
      when = 'La fecha objetivo es hoy';
    } else {
      when = daysLeft == 1
          ? 'Falta 1 día (${formatDate(goal.targetDate)})'
          : 'Faltan $daysLeft días (${formatDate(goal.targetDate)})';
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: MergeSemantics(
        child: Semantics(
          button: opensDetail,
          child: InkWell(
            onTap: opensDetail
                ? () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => GoalDetailScreen(goalId: goal.id),
                    ),
                  )
                : null,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        goal.isCompleted
                            ? Icons.emoji_events
                            : Icons.flag_outlined,
                        color: goal.isCompleted
                            ? AppColors.sun
                            : AppColors.brand,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          goal.title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Text(
                        '$percent %',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // El porcentaje ya se lee en el encabezado de la tarjeta.
                  ExcludeSemantics(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: goal.progress,
                        minHeight: 10,
                        color: goal.isCompleted
                            ? AppColors.sun
                            : AppColors.brand,
                        backgroundColor: AppColors.brandLight,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${formatMoney(goal.savedAmount)} de '
                    '${formatMoney(goal.targetAmount)}'
                    '${goal.isCompleted ? '' : ' · faltan ${formatMoney(goal.remaining)}'}',
                  ),
                  const SizedBox(height: 2),
                  Text(
                    when,
                    style: TextStyle(
                      color: daysLeft < 0 && !goal.isCompleted
                          ? Colors.red.shade700
                          : Colors.grey.shade700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Detalle de una meta: progreso, aportes, retiros e historial.
class GoalDetailScreen extends StatefulWidget {
  const GoalDetailScreen({super.key, required this.goalId});

  final int goalId;

  @override
  State<GoalDetailScreen> createState() => _GoalDetailScreenState();
}

class _GoalDetailScreenState extends State<GoalDetailScreen>
    with ReloadOnAppChange<GoalDetailScreen> {
  SavingsGoal? _goal;
  List<SavingsContribution> _movements = const [];
  String? _error;
  bool _deleted = false;

  @override
  Future<void> reload() async {
    if (_deleted) return;
    final app = AppScope.read(context);
    final key = loadKey;
    final service = SavingsGoalService();
    try {
      final goal = await service.getGoal(app.currentUser.id, widget.goalId);
      final movements = await service.getContributions(
        app.currentUser.id,
        widget.goalId,
      );
      if (!mounted || key != loadKey) return;
      setState(() {
        _goal = goal;
        _movements = movements;
        _error = null;
      });
    } catch (e) {
      if (mounted && key == loadKey) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _movement({required bool withdrawal}) async {
    final goal = _goal!;
    final saved = await showFormSheet<bool>(
      context,
      SavingsMovementForm(goal: goal, withdrawal: withdrawal),
    );
    if (saved == true && mounted) {
      showAppMessage(
        context,
        withdrawal ? 'Retiro registrado.' : 'Aporte registrado.',
      );
    }
  }

  Future<void> _edit() async {
    final saved = await showFormSheet<bool>(context, GoalForm(goal: _goal));
    if (saved == true && mounted) showAppMessage(context, 'Meta actualizada.');
  }

  Future<void> _deleteGoal() async {
    final goal = _goal!;
    final ok = await confirmAction(
      context,
      title: 'Eliminar meta',
      message:
          '¿Eliminar la meta "${goal.title}" y su historial de aportes? '
          'Esta acción no se puede deshacer.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final app = AppScope.read(context);
    try {
      await SavingsGoalService().deleteGoal(
        userId: app.currentUser.id,
        goalId: goal.id,
      );
      _deleted = true;
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      app.dataChanged();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(const SnackBar(content: Text('Meta eliminada.')));
    } catch (e) {
      if (mounted) showAppMessage(context, friendlyError(e));
    }
  }

  Future<void> _deleteMovement(SavingsContribution movement) async {
    final kind = movement.isWithdrawal ? 'retiro' : 'aporte';
    final ok = await confirmAction(
      context,
      title: 'Eliminar $kind',
      message:
          '¿Eliminar el $kind de ${formatMoney(movement.amount.abs())} del '
          '${formatDate(movement.date)}?',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final app = AppScope.read(context);
    try {
      await SavingsGoalService().deleteContribution(
        userId: app.currentUser.id,
        contributionId: movement.id,
      );
      app.dataChanged();
      if (mounted) showAppMessage(context, 'Movimiento eliminado.');
    } catch (e) {
      if (mounted) showAppMessage(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final goal = _goal;
    return Scaffold(
      appBar: AppBar(
        title: Text(goal?.title ?? 'Meta de ahorro'),
        actions: [
          if (goal != null)
            EditDeleteMenu(
              tooltip: 'Opciones de la meta',
              onEdit: _edit,
              onDelete: _deleteGoal,
            ),
        ],
      ),
      body: goal == null
          ? (_error != null
                ? EmptyState(
                    icon: Icons.error_outline,
                    message: _error!,
                    actionLabel: 'Reintentar',
                    onAction: reload,
                  )
                : const Center(child: CircularProgressIndicator()))
          : AppListView(
              onRefresh: reload,
              children: [
                GoalCard(goal: goal, opensDetail: false),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: goal.isCompleted
                            ? null
                            : () => _movement(withdrawal: false),
                        icon: const Icon(Icons.add),
                        label: const Text('Aportar'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: goal.savedAmount > 0
                            ? () => _movement(withdrawal: true)
                            : null,
                        icon: const Icon(Icons.remove),
                        label: const Text('Retirar'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Text(
                  'Historial',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (_movements.isEmpty)
                  const Text('Todavía no hay aportes en esta meta.')
                else
                  Card(
                    child: Column(
                      children: [
                        for (final m in _movements)
                          ListTile(
                            leading: Icon(
                              m.isWithdrawal
                                  ? Icons.south_west
                                  : Icons.north_east,
                              color: m.isWithdrawal
                                  ? AppColors.expense
                                  : AppColors.income,
                            ),
                            title: Text(m.isWithdrawal ? 'Retiro' : 'Aporte'),
                            subtitle: Text(formatDate(m.date)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  formatMoney(m.amount),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Eliminar movimiento',
                                  onPressed: () => _deleteMovement(m),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
