import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/forms/add_movement.dart';
import '../widgets/forms/goal_forms.dart';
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

  void _goTo(int index) => setState(() {
    _index = index;
    _menuOpen = false;
  });

  /// El botón + de Inicio está desplegado.
  bool _menuOpen = false;

  /// Evita que un doble toque abra dos formularios (y se guarde dos veces
  /// lo mismo).
  bool _adding = false;

  Future<void> _add(Future<void> Function(BuildContext) open) async {
    if (_adding) return;
    _adding = true;
    setState(() => _menuOpen = false);
    try {
      await open(context);
    } finally {
      _adding = false;
    }
  }

  static Future<void> _addGoal(BuildContext context) async {
    final saved = await showFormSheet<bool>(context, const GoalForm());
    if (saved == true && context.mounted) {
      showAppMessage(context, 'Meta creada.');
    }
  }

  /// Inicio tiene el botón + con ingreso y gasto; Metas, el suyo. Gastos e
  /// Ingresos son el historial: ahí solo se corrige o elimina.
  Widget? _fab() {
    if (_index == 3) {
      return FloatingActionButton.extended(
        onPressed: () => _add(_addGoal),
        icon: const Icon(Icons.add),
        label: const Text('Meta'),
        tooltip: 'Agregar meta',
      );
    }
    if (_index != 0) return null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (_menuOpen) ...[
          FloatingActionButton.extended(
            heroTag: null,
            backgroundColor: AppColors.income,
            foregroundColor: Colors.white,
            onPressed: () => _add(addIncome),
            icon: const Icon(Icons.add),
            label: const Text('Ingreso'),
            tooltip: 'Agregar ingreso',
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: null,
            // Más oscuro que el naranja de los gráficos, para que el texto
            // blanco se lea bien.
            backgroundColor: const Color(0xFFB35900),
            foregroundColor: Colors.white,
            onPressed: () => _add(addExpense),
            icon: const Icon(Icons.add),
            label: const Text('Gasto'),
            tooltip: 'Agregar gasto',
          ),
          const SizedBox(height: 12),
        ],
        FloatingActionButton(
          heroTag: null,
          onPressed: () => setState(() => _menuOpen = !_menuOpen),
          tooltip: _menuOpen ? 'Cerrar' : 'Agregar',
          child: Icon(_menuOpen ? Icons.close : Icons.add),
        ),
      ],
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
          child: Stack(
            children: [
              IndexedStack(index: _index, children: tabs),
              // Con el botón + desplegado, tocar fuera lo cierra.
              if (_menuOpen)
                Positioned.fill(
                  child: Semantics(
                    label: 'Cerrar opciones',
                    button: true,
                    child: GestureDetector(
                      onTap: () => setState(() => _menuOpen = false),
                      child: const ColoredBox(color: Colors.black38),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );

    // Botón "atrás" de Android (o gesto atrás): desde otra pestaña vuelve a
    // Inicio en lugar de cerrar la app de golpe.
    return PopScope(
      canPop: _index == 0 && !_menuOpen,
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
