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

  factory Expense.fromMap(Map<String, Object?> map) => Expense(
    id: map['id'] as int,
    category: map['category'] as String,
    description: (map['description'] as String?) ?? '',
    amount: (map['amount'] as num).toDouble(),
    date: DateTime.parse(map['date'] as String),
  );
}
