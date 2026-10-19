/// A manual reset of a budget (the `budget_resets` table). [at] is UTC epoch
/// ms; a reset starts a new period then.
final class BudgetReset {
  const BudgetReset({required this.budgetId, required this.at});

  final String budgetId;
  final int at;

  @override
  bool operator ==(Object other) =>
      other is BudgetReset && other.budgetId == budgetId && other.at == at;

  @override
  int get hashCode => Object.hash(budgetId, at);

  @override
  String toString() => 'BudgetReset($budgetId, at $at)';
}
