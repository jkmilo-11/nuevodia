class Expense {
  const Expense({
    required this.id,
    required this.category,
    required this.description,
    required this.amount,
    required this.date,
    this.wallet = '',
  });

  final int id;
  final String category;
  final String description;
  final double amount;
  final DateTime date;

  /// Con qué se pagó (ver `Wallet`); vacío si no se indicó.
  final String wallet;
}
