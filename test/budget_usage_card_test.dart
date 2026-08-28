// Widget tests for the dashboard BudgetUsageCard.
//
// They pin the loading / error / empty / normal / over-budget behavior:
//   - loading shows a spinner ONLY while a provider is actually loading and
//     never renders the amount on top of it,
//   - error shows a calm message, never an endless loader,
//   - empty shows a wallet empty-state instead of a 0% ring,
//   - the math reuses BudgetCalculator (paid bills + active subscriptions +
//     normalized category matching), so the dashboard matches the budget
//     feature,
//   - over-budget reports the real percentage (120%) while the ring stays
//     full and turns danger-coloured.
//
// Providers are overridden with in-memory streams; no Firebase is involved.

import 'dart:async';

import 'package:billflow/core/theme/app_colors.dart';
import 'package:billflow/features/dashboard/widgets/budget_usage_card.dart';
import 'package:billflow/shared/models/models.dart';
import 'package:billflow/shared/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

BillModel _bill({
  required String id,
  required String category,
  required double amount,
  String status = 'paid',
  DateTime? dueDate,
}) {
  final now = DateTime.now();
  return BillModel(
    id: id,
    userId: 'u1',
    billerName: id,
    category: category,
    amount: amount,
    dueDate: dueDate ?? DateTime(now.year, now.month, 10),
    recurrence: 'monthly',
    status: status,
    createdAt: DateTime(now.year, now.month - 1, 1),
  );
}

SubscriptionModel _sub({
  required String id,
  required String category,
  double amount = 100,
  String billingCycle = 'monthly',
  bool isActive = true,
}) {
  final now = DateTime.now();
  return SubscriptionModel(
    id: id,
    userId: 'u1',
    billId: '',
    serviceName: id,
    category: category,
    amount: amount,
    billingCycle: billingCycle,
    isActive: isActive,
    nextBillingDate: DateTime(now.year, now.month + 1, 1),
    priceHistory: const [],
    createdAt: DateTime(now.year, now.month - 1, 1),
  );
}

BudgetModel _budget({required String category, required double limit}) {
  final now = DateTime.now();
  return BudgetModel(
    id: 'budget_$category',
    userId: 'u1',
    category: category,
    monthlyLimit: limit,
    month: now.month,
    year: now.year,
  );
}

Widget _scope({
  List<BudgetModel> budgets = const [],
  List<BillModel> bills = const [],
  List<SubscriptionModel> subs = const [],
  Brightness brightness = Brightness.light,
}) {
  return ProviderScope(
    overrides: [
      budgetsProvider.overrideWith((ref) => Stream.value(budgets)),
      billsProvider.overrideWith((ref) => Stream.value(bills)),
      subscriptionsProvider.overrideWith((ref) => Stream.value(subs)),
    ],
    child: MaterialApp(
      theme: brightness == Brightness.dark
          ? ThemeData.dark()
          : ThemeData.light(),
      home: const Scaffold(body: BudgetUsageCard()),
    ),
  );
}

CircularProgressIndicator _ring(WidgetTester tester) {
  return tester.widget<CircularProgressIndicator>(
    find.byType(CircularProgressIndicator),
  );
}

void main() {
  setUp(() {
    initializeDateFormatting('tr');
  });

  testWidgets('loading shows a spinner only while loading, never the amount', (
    tester,
  ) async {
    final completer = Completer<List<BudgetModel>>();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          budgetsProvider.overrideWith((ref) => completer.future.asStream()),
          billsProvider.overrideWith(
            (ref) => Stream.value(const <BillModel>[]),
          ),
          subscriptionsProvider.overrideWith(
            (ref) => Stream.value(const <SubscriptionModel>[]),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: BudgetUsageCard())),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('0%'), findsNothing);
    expect(find.textContaining('yüklenemedi'), findsNothing);

    // Data arrives: the spinner is replaced by the amount, not overlapped by it.
    completer.complete([_budget(category: 'Elektrik', limit: 1000)]);
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(_ring(tester).value, closeTo(0.0, 0.001));
    expect(find.text('0%'), findsOneWidget);
  });

  testWidgets('error shows a calm message, never an endless loader', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          budgetsProvider.overrideWith(
            (ref) => Stream<List<BudgetModel>>.error(Exception('offline')),
          ),
          billsProvider.overrideWith(
            (ref) => Stream.value(const <BillModel>[]),
          ),
          subscriptionsProvider.overrideWith(
            (ref) => Stream.value(const <SubscriptionModel>[]),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: BudgetUsageCard())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.textContaining('yüklenemedi'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
  });

  testWidgets('empty state shows a wallet hint instead of a 0% ring', (
    tester,
  ) async {
    await tester.pumpWidget(_scope());
    await tester.pumpAndSettle();

    expect(find.text('Bütçe Kullanımı'), findsOneWidget);
    expect(find.text('Henüz bütçe tanımlı değil'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('0%'), findsNothing);
  });

  testWidgets(
    'normal state counts only paid bills of the month and renders the ring '
    'and category bar',
    (tester) async {
      final now = DateTime.now();
      await tester.pumpWidget(
        _scope(
          budgets: [_budget(category: 'Elektrik', limit: 1000)],
          bills: [
            _bill(id: 'b1', category: 'Elektrik', amount: 300),
            // Pending bills must NOT count toward usage.
            _bill(
              id: 'b2',
              category: 'Elektrik',
              amount: 200,
              status: 'pending',
            ),
            // Other-month bills must NOT count either.
            _bill(
              id: 'b3',
              category: 'Elektrik',
              amount: 500,
              dueDate: DateTime(now.year, now.month - 1, 15),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // 300 / 1000 = 30%, not 50% or 100%.
      expect(find.text('30%'), findsOneWidget);
      expect(_ring(tester).value, closeTo(0.3, 0.001));
      expect(_ring(tester).valueColor!.value, AppColors.primaryContainerLight);
      expect(find.text('₺300,00 / ₺1.000,00'), findsOneWidget);
      expect(find.text('₺300,00 / ₺1.000,00 (30%)'), findsOneWidget);
    },
  );

  testWidgets(
    'subscriptions count toward the aggregate Abonelikler budget, yearly '
    'normalized to its monthly share',
    (tester) async {
      await tester.pumpWidget(
        _scope(
          budgets: [_budget(category: 'Abonelikler', limit: 1000)],
          subs: [
            _sub(id: 'netflix', category: 'Eğlence', amount: 100),
            // 1200/yr == 100/mo.
            _sub(
              id: 'adobe',
              category: 'Yazılım',
              amount: 1200,
              billingCycle: 'yearly',
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // 100 + 1200/12 = 200 / 1000 = 20%.
      expect(find.text('20%'), findsOneWidget);
      expect(_ring(tester).value, closeTo(0.2, 0.001));
      expect(find.text('₺200,00 / ₺1.000,00'), findsOneWidget);
      expect(find.text('₺200,00 / ₺1.000,00 (20%)'), findsOneWidget);
    },
  );

  testWidgets('normalized categories reuse BudgetCalculator (Faturalar)', (
    tester,
  ) async {
    await tester.pumpWidget(
      _scope(
        budgets: [_budget(category: 'Faturalar', limit: 1000)],
        bills: [
          // 'internet' normalizes into the Faturalar bill-category set.
          _bill(id: 'b1', category: 'İnternet', amount: 250),
          // 'market' is not a bill category; it must be excluded.
          _bill(id: 'b2', category: 'Market', amount: 300),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // 250 / 1000 = 25%, not 55%.
    expect(find.text('25%'), findsOneWidget);
    expect(_ring(tester).value, closeTo(0.25, 0.001));
    expect(find.text('₺250,00 / ₺1.000,00'), findsOneWidget);
    expect(find.text('₺250,00 / ₺1.000,00 (25%)'), findsOneWidget);
  });

  testWidgets(
    'over-budget reports the real percentage with a full danger ring',
    (tester) async {
      await tester.pumpWidget(
        _scope(
          budgets: [_budget(category: 'Elektrik', limit: 1000)],
          bills: [_bill(id: 'b1', category: 'Elektrik', amount: 1200)],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('120%'), findsOneWidget);
      expect(_ring(tester).value, 1.0);
      expect(_ring(tester).valueColor!.value, AppColors.danger);
      expect(find.text('₺1.200,00 / ₺1.000,00 (120%)'), findsOneWidget);
    },
  );

  testWidgets('dark theme over-budget renders without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _scope(
        budgets: [_budget(category: 'Elektrik', limit: 1000)],
        bills: [_bill(id: 'b1', category: 'Elektrik', amount: 1200)],
        brightness: Brightness.dark,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('120%'), findsOneWidget);
    expect(_ring(tester).value, 1.0);
    expect(_ring(tester).valueColor!.value, AppColors.danger);
  });
}
