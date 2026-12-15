class SavingsGoal {
  const SavingsGoal({
    required this.id,
    required this.title,
    required this.targetAmount,
    required this.savedAmount,
    required this.targetDate,
  });

  final int id;
  final String title;
  final double targetAmount;
  final double savedAmount;
  final DateTime targetDate;

  factory SavingsGoal.fromMap(Map<String, Object?> map) => SavingsGoal(
    id: map['id'] as int,
    title: map['title'] as String,
    targetAmount: (map['target_amount'] as num).toDouble(),
    savedAmount: (map['saved_amount'] as num).toDouble(),
    targetDate: DateTime.parse(map['target_date'] as String),
  );

  double get remaining =>
      (targetAmount - savedAmount).clamp(0, double.infinity).toDouble();

  double get progress =>
      targetAmount <= 0 ? 0 : (savedAmount / targetAmount).clamp(0.0, 1.0);

  bool get isCompleted =>
      (savedAmount * 100).round() >= (targetAmount * 100).round();
}

/// Un aporte (monto positivo) o un retiro (monto negativo) de una meta.
class SavingsContribution {
  const SavingsContribution({
    required this.id,
    required this.goalId,
    required this.amount,
    required this.date,
  });

  final int id;
  final int goalId;
  final double amount;
  final DateTime date;

  bool get isWithdrawal => amount < 0;

  factory SavingsContribution.fromMap(Map<String, Object?> map) =>
      SavingsContribution(
        id: map['id'] as int,
        goalId: map['goal_id'] as int,
        amount: (map['amount'] as num).toDouble(),
        date: DateTime.parse(map['date'] as String),
      );
}
