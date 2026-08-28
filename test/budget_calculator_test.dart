// Unit tests for the budget spent-for aggregation.
//
// The 'Abonelikler' budget is an aggregate: it sums every active subscription
// regardless of the subscription's own category (and normalizes yearly plans to
// their monthly share). Regular category budgets only take the subscriptions
// and paid bills that belong to that category. No Firebase backend is involved.

import 'package:billflow/features/budget/budget_calculator.dart';
import 'package:billflow/shared/models/bill_model.dart';
import 'package:billflow/shared/models/subscription_model.dart';
import 'package:flutter_test/flutter_test.dart';

BillModel _bill({
  required String id,
  required String category,
  required double amount,
  String status = 'paid',
  DateTime? dueDate,
}) {
  return BillModel(
    id: id,
    userId: 'u1',
    billerName: id,
    category: category,
    amount: amount,
    dueDate: dueDate ?? DateTime(2026, 8, 10),
    recurrence: 'monthly',
    status: status,
    createdAt: DateTime(2026, 1, 1),
  );
}

SubscriptionModel _sub({
  required String id,
  required String category,
  double amount = 100,
  String billingCycle = 'monthly',
  bool isActive = true,
}) {
  return SubscriptionModel(
    id: id,
    userId: 'u1',
    billId: '',
    serviceName: id,
    category: category,
    amount: amount,
    billingCycle: billingCycle,
    isActive: isActive,
    nextBillingDate: DateTime(2026, 9, 1),
    priceHistory: const [],
    createdAt: DateTime(2026, 1, 1),
  );
}

void main() {
  group('BudgetCalculator.subscriptionsSpentFor', () {
    test('aggregate Abonelikler budget sums ALL active subscriptions '
        'regardless of category', () {
      final subs = [
        _sub(id: 'netflix', category: 'Eğlence', amount: 100),
        _sub(
          id: 'adobe',
          category: 'Yazılım',
          amount: 1200,
          billingCycle: 'yearly',
        ),
        _sub(id: 'spotify', category: 'Eğlence', amount: 50),
      ];

      // 100 + 1200/12 + 50 = 250.
      expect(BudgetCalculator.subscriptionsSpentFor(subs, 'Abonelikler'), 250);
    });

    test('inactive subscriptions are excluded from the aggregate', () {
      final subs = [
        _sub(id: 'netflix', category: 'Eğlence', amount: 100),
        _sub(id: 'spotify', category: 'Eğlence', amount: 50, isActive: false),
      ];

      expect(BudgetCalculator.subscriptionsSpentFor(subs, 'Abonelikler'), 100);
    });

    test('a regular category budget only matches that category', () {
      final subs = [
        _sub(id: 'netflix', category: 'Eğlence', amount: 100),
        _sub(id: 'adobe', category: 'Yazılım', amount: 200),
      ];

      expect(BudgetCalculator.subscriptionsSpentFor(subs, 'Yazılım'), 200);
      expect(BudgetCalculator.subscriptionsSpentFor(subs, 'Eğlence'), 100);
    });
  });

  group('BudgetCalculator.spentFor', () {
    test('aggregate Abonelikler budget includes all active subscriptions '
        'and no unrelated bills', () {
      final bills = [_bill(id: 'b1', category: 'Elektrik', amount: 300)];
      final subs = [
        _sub(id: 'netflix', category: 'Eğlence', amount: 100),
        _sub(
          id: 'adobe',
          category: 'Yazılım',
          amount: 1200,
          billingCycle: 'yearly',
        ),
      ];

      // 100 + 1200/12 = 200. The Elektrik bill is not part of the aggregate.
      expect(
        BudgetCalculator.spentFor(bills, subs, 'Abonelikler', 8, 2026),
        200,
      );
    });

    test('regular category budgets take their own bills and subscriptions', () {
      final bills = [
        _bill(id: 'b1', category: 'Elektrik', amount: 300),
        _bill(
          id: 'b2',
          category: 'Yazılım',
          amount: 40,
          dueDate: DateTime(2026, 8, 20),
        ),
      ];
      final subs = [
        _sub(id: 'adobe', category: 'Yazılım', amount: 200),
        _sub(id: 'netflix', category: 'Eğlence', amount: 100),
      ];

      // Only the August paid Elektrik bill (bills are month/year filtered).
      expect(BudgetCalculator.spentFor(bills, subs, 'Elektrik', 8, 2026), 300);
      // Only the August Yazılım bill + the Yazılım subscription.
      expect(BudgetCalculator.spentFor(bills, subs, 'Yazılım', 8, 2026), 240);
      // The July bill is outside the requested month.
      expect(BudgetCalculator.spentFor(bills, subs, 'Yazılım', 7, 2026), 200);
    });

    test('Faturalar budget matches the bill category set', () {
      final bills = [
        _bill(id: 'b1', category: 'İnternet', amount: 250),
        _bill(id: 'b2', category: 'Market', amount: 120),
      ];

      expect(
        BudgetCalculator.spentFor(bills, const [], 'Faturalar', 8, 2026),
        250,
      );
    });
  });
}
