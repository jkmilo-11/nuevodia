/// Dinero disponible acumulado: lo que había al empezar, más los ingresos,
/// menos los gastos y lo apartado en metas.
class Balance {
  const Balance({
    required this.opening,
    required this.income,
    required this.expenses,
    required this.savings,
  });

  /// Dinero que el usuario tenía antes de usar la app (0 si no lo indicó).
  final double opening;
  final double income;
  final double expenses;
  final double savings;

  double get available =>
      ((opening + income - expenses - savings) * 100).round() / 100;

  /// Hay de dónde gastar: al menos un ingreso o un saldo inicial.
  bool get hasFunds => opening > 0 || income > 0;
}
