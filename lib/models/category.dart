import 'package:material_ui/material_ui.dart';

/// Grupo del presupuesto 50/30/20 al que pertenece una categoría.
enum BudgetGroup {
  needs('Necesidades'),
  wants('Deseos');

  const BudgetGroup(this.label);
  final String label;
}

/// Categoría de gasto con su grupo del presupuesto y su icono.
class ExpenseCategory {
  const ExpenseCategory(this.name, this.group, this.icon);

  final String name;
  final BudgetGroup group;
  final IconData icon;

  static const List<ExpenseCategory> all = [
    ExpenseCategory('Alimentación', BudgetGroup.needs, Icons.restaurant),
    ExpenseCategory('Transporte', BudgetGroup.needs, Icons.directions_bus),
    ExpenseCategory('Vivienda', BudgetGroup.needs, Icons.home_outlined),
    ExpenseCategory('Servicios', BudgetGroup.needs, Icons.bolt_outlined),
    ExpenseCategory('Salud', BudgetGroup.needs, Icons.favorite_outline),
    ExpenseCategory('Educación', BudgetGroup.needs, Icons.school_outlined),
    ExpenseCategory('Entretenimiento', BudgetGroup.wants, Icons.movie_outlined),
    ExpenseCategory('Otros', BudgetGroup.wants, Icons.category_outlined),
  ];

  static List<String> get names => [for (final c in all) c.name];

  /// Busca una categoría por nombre, sin importar tildes ni mayúsculas.
  /// Las que no se reconocen se tratan como "Otros" (un deseo).
  static ExpenseCategory byName(String name) {
    final key = _normalize(name);
    for (final category in all) {
      if (_normalize(category.name) == key) return category;
    }
    return all.last;
  }

  static String _normalize(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u');
}
