class Income {
  const Income({
    required this.id,
    required this.month,
    required this.description,
    required this.grossIncome,
    required this.deductions,
    required this.netIncome,
  });

  final int id;

  /// Mes en formato `AAAA-MM`.
  final String month;
  final String description;
  final double grossIncome;
  final double deductions;
  final double netIncome;
}
