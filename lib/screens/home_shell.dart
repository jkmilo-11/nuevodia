import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/forms/expense_form.dart';
import '../widgets/forms/goal_forms.dart';
import '../widgets/forms/income_form.dart';
import 'analysis_tab.dart';
import 'dashboard_tab.dart';
import 'expenses_tab.dart';
import 'goals_tab.dart';
import 'income_tab.dart';
import 'profile_screen.dart';

/// Pantalla principal con navegación inferior (o lateral en pantallas
/// anchas) entre Inicio, Gastos, Ingresos, Metas y Análisis.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  static const double wideLayoutWidth = 900;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _Destination {
  const _Destination(
    this.label,
    this.icon,
    this.selectedIcon,
    this.title, {
    this.showsMonth = true,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String title;
  final bool showsMonth;
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  /// Al volver a la app (por ejemplo, desde otra app del teléfono) se
  /// revisa si empezó un mes nuevo.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (mounted) AppScope.read(context).checkMonthChange();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  static const _destinations = [
    _Destination('Inicio', Icons.home_outlined, Icons.home, 'NuevoDia'),
    _Destination(
      'Gastos',
      Icons.receipt_long_outlined,
      Icons.receipt_long,
      'Mis gastos',
    ),
    _Destination(
      'Ingresos',
      Icons.account_balance_wallet_outlined,
      Icons.account_balance_wallet,
      'Mis ingresos',
    ),
    _Destination(
      'Metas',
      Icons.savings_outlined,
      Icons.savings,
      'Metas de ahorro',
      showsMonth: false,
    ),
    _Destination(
      'Análisis',
      Icons.insights_outlined,
      Icons.insights,
      'Análisis del mes',
    ),
  ];

  void _goTo(int index) => setState(() => _index = index);

  /// Evita que un doble toque en el botón flotante abra dos formularios
  /// (y se guarde dos veces lo mismo).
  bool _adding = false;

  Future<void> _add() async {
    if (_adding) return;
    _adding = true;
    try {
      await _openAddForm();
    } finally {
      _adding = false;
    }
  }

  Future<void> _openAddForm() async {
    final app = AppScope.read(context);
    final Widget form = switch (_index) {
      2 => IncomeForm(initialMonth: app.month),
      3 => const GoalForm(),
      _ => ExpenseForm(initialDate: app.month),
    };
    final saved = await showFormSheet<bool>(context, form);
    if (saved == true && mounted) {
      showAppMessage(context, switch (_index) {
        2 => 'Ingreso guardado.',
        3 => 'Meta creada.',
        _ => 'Gasto guardado.',
      });
    }
  }

  Widget? _fab() {
    final label = switch (_index) {
      0 || 1 => 'Gasto',
      2 => 'Ingreso',
      3 => 'Meta',
      _ => null,
    };
    if (label == null) return null;
    return FloatingActionButton.extended(
      onPressed: _add,
      icon: const Icon(Icons.add),
      label: Text(label),
      tooltip: 'Agregar ${label.toLowerCase()}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final user = app.user;
    if (user == null) return const SizedBox.shrink();
    final destination = _destinations[_index];
    final wide = MediaQuery.sizeOf(context).width >= HomeShell.wideLayoutWidth;

    final tabs = [
      DashboardTab(onNavigate: _goTo),
      const ExpensesTab(),
      const IncomeTab(),
      const GoalsTab(),
      const AnalysisTab(),
    ];

    final body = Column(
      children: [
        if (destination.showsMonth)
          MonthSelector(month: app.month, onChanged: app.setMonth),
        if (destination.showsMonth) const Divider(height: 1),
        Expanded(
          child: IndexedStack(index: _index, children: tabs),
        ),
      ],
    );

    // Botón "atrás" de Android (o gesto atrás): desde otra pestaña vuelve a
    // Inicio en lugar de cerrar la app de golpe.
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goTo(0);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Semantics(
            label: destination.title,
            child: Text(destination.title),
          ),
          actions: [
            IconButton(
              tooltip: 'Mi perfil',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              ),
              icon: CircleAvatar(
                radius: 15,
                backgroundColor: Colors.white,
                child: Text(
                  user.name.characters.first.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: wide
            ? Row(
                children: [
                  NavigationRail(
                    selectedIndex: _index,
                    onDestinationSelected: _goTo,
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      for (final d in _destinations)
                        NavigationRailDestination(
                          icon: Icon(d.icon),
                          selectedIcon: Icon(d.selectedIcon),
                          label: Text(d.label),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: body),
                ],
              )
            : body,
        floatingActionButton: _fab(),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: _goTo,
                destinations: [
                  for (final d in _destinations)
                    NavigationDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.selectedIcon),
                      label: d.label,
                    ),
                ],
              ),
      ),
    );
  }
}
