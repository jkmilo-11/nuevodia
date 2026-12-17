class Expense {
  const Expense({
    required this.id,
    required this.category,
    required this.description,
    required this.amount,
    required this.date,
  });

  final int id;
  final String category;
  final String description;
  final double amount;
  final DateTime date;
}
