import '../../shared/models/bill_model.dart';
import '../../shared/models/subscription_model.dart';

class BudgetCalculator {
  static const _billCategories = {
    'elektrik',
    'internet',
    'kira',
    'su',
    'dogalgaz',
    'sigorta',
    'telefon',
    'fatura',
    'faturalar',
  };

  static String normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll('ı', 'i')
        .replaceAll('ş', 's')
        .replaceAll('ğ', 'g')
        .replaceAll('ü', 'u')
        .replaceAll('ö', 'o')
        .replaceAll('ç', 'c')
        .trim();
  }

  static bool matches(String budgetCategory, String itemCategory) {
    final budget = normalize(budgetCategory);
    final item = normalize(itemCategory);
    if (budget == item) return true;
    if (budget == 'faturalar') return _billCategories.contains(item);
    if (budget == 'abonelikler' || budget == 'abonelik') {
      return item == 'abonelik' || item == 'abonelikler';
    }
    return false;
  }

  static double billsSpentFor(
    List<BillModel> bills,
    String category,
    int month,
    int year,
  ) {
    return bills
        .where(
          (bill) =>
              bill.status == 'paid' &&
              bill.dueDate.month == month &&
              bill.dueDate.year == year &&
              matches(category, bill.category),
        )
        .fold<double>(0, (sum, bill) => sum + bill.amount);
  }

  static bool _isAggregateSubscriptionBudget(String category) {
    final budget = normalize(category);
    return budget == 'abonelikler' || budget == 'abonelik';
  }

  /// Spending contributed by active subscriptions to a budget.
  ///
  /// A subscription budget ('Abonelikler') is an aggregate: it sums every
  /// active subscription regardless of its own category. Regular budgets only
  /// match subscriptions whose category matches the budget.
  static double subscriptionsSpentFor(
    List<SubscriptionModel> subscriptions,
    String category,
  ) {
    final aggregate = _isAggregateSubscriptionBudget(category);
    return subscriptions
        .where(
          (subscription) =>
              subscription.isActive &&
              (aggregate || matches(category, subscription.category)),
        )
        .fold<double>(
          0,
          (sum, subscription) =>
              sum +
              (subscription.billingCycle == 'yearly'
                  ? subscription.amount / 12
                  : subscription.amount),
        );
  }

  static double spentFor(
    List<BillModel> bills,
    List<SubscriptionModel> subscriptions,
    String category,
    int month,
    int year,
  ) {
    return billsSpentFor(bills, category, month, year) +
        subscriptionsSpentFor(subscriptions, category);
  }
}
