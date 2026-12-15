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

  factory Income.fromMap(Map<String, Object?> map) => Income(
    id: map['id'] as int,
    month: map['month'] as String,
    description: (map['description'] as String?) ?? '',
    grossIncome: (map['gross_income'] as num).toDouble(),
    deductions: (map['deductions'] as num).toDouble(),
    netIncome: (map['net_income'] as num).toDouble(),
  );
}
