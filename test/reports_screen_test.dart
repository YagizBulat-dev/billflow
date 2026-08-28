// Widget tests for the Reports & Insights spending trend chart.
//
// They prove that the period filter actually drives the chart: the number of
// points and the axis labels follow the selected range (single-month filter
// shows a short previous+current range instead of all 12 months), and the
// touch tooltip reports the real monthly value for the touched point.
//
// The Firestore-backed providers are overridden with in-memory streams, so no
// Firebase backend is involved.

import 'package:billflow/features/reports/screens/reports_screen.dart';
import 'package:billflow/shared/models/models.dart';
import 'package:billflow/shared/providers/providers.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

const _shortMonths = [
  'Oca',
  'Şub',
  'Mar',
  'Nis',
  'May',
  'Haz',
  'Tem',
  'Ağu',
  'Eyl',
  'Eki',
  'Kas',
  'Ara',
];

const _fullMonths = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık',
];

PaymentModel _payment({
  required String id,
  required double amountPaid,
  required DateTime paidDate,
  String? billId,
}) {
  return PaymentModel(
    id: id,
    userId: 'u1',
    billId: billId ?? id,
    paidDate: paidDate,
    amountPaid: amountPaid,
    method: 'bank_transfer',
  );
}

Widget _scope({
  List<PaymentModel> payments = const [],
  List<BillModel> bills = const [],
  List<SubscriptionModel> subs = const [],
  List<BudgetModel> budgets = const [],
}) {
  return ProviderScope(
    overrides: [
      billsProvider.overrideWith((ref) => Stream.value(bills)),
      subscriptionsProvider.overrideWith((ref) => Stream.value(subs)),
      budgetsProvider.overrideWith((ref) => Stream.value(budgets)),
      paymentsProvider.overrideWith((ref) => Stream.value(payments)),
    ],
    child: const MaterialApp(home: Scaffold(body: ReportsScreen())),
  );
}

Future<void> _selectPeriod(WidgetTester tester, String label) async {
  await tester.tap(find.text('Bu Ay'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Bu Ay filter charts only the previous and current month', (
    tester,
  ) async {
    final now = DateTime.now();
    final prevMonth = DateTime(now.year, now.month - 1, 1);

    await tester.pumpWidget(
      _scope(
        payments: [
          _payment(
            id: 'p1',
            amountPaid: 50,
            paidDate: DateTime(prevMonth.year, prevMonth.month, 15),
          ),
          _payment(
            id: 'p2',
            amountPaid: 100,
            paidDate: DateTime(now.year, now.month, 15),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    final chart = tester.widget<LineChart>(find.byType(LineChart));
    final spots = chart.data.lineBarsData.single.spots;

    // A short context range (previous + current month), never all 12 months.
    expect(spots.length, 2);
    expect(spots[0].y, 50);
    expect(spots[1].y, 100);

    // Axis labels reflect the two months actually shown.
    expect(find.text(_shortMonths[prevMonth.month - 1]), findsWidgets);
    expect(find.text(_shortMonths[now.month - 1]), findsWidgets);

    // A month outside the short range is not labelled.
    final outsideMonth = DateTime(now.year, now.month - 2, 1);
    expect(find.text(_shortMonths[outsideMonth.month - 1]), findsNothing);

    // Title names the short range, e.g. "Eylül – Ekim 2026 Harcama Trendi".
    final title =
        '${_fullMonths[prevMonth.month - 1]} – ${_fullMonths[now.month - 1]} '
        '${now.year} Harcama Trendi';
    expect(find.text(title), findsOneWidget);
  });

  testWidgets('Bu Yıl filter charts all 12 months of the current year', (
    tester,
  ) async {
    final now = DateTime.now();

    await tester.pumpWidget(
      _scope(
        payments: [
          _payment(
            id: 'p1',
            amountPaid: 120,
            paidDate: DateTime(now.year, 3, 10),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await _selectPeriod(tester, 'Bu Yıl');

    final chart = tester.widget<LineChart>(find.byType(LineChart));
    final spots = chart.data.lineBarsData.single.spots;

    expect(spots.length, 12);
    expect(spots[2].y, 120); // March payment lands on its month only.
    expect(spots[0].y, 0);

    expect(find.text('${now.year} Harcama Trendi'), findsOneWidget);
  });

  testWidgets('Son 3 Ay filter charts exactly the last three months', (
    tester,
  ) async {
    final now = DateTime.now();

    await tester.pumpWidget(_scope());
    await tester.pumpAndSettle();

    await _selectPeriod(tester, 'Son 3 Ay');

    final chart = tester.widget<LineChart>(find.byType(LineChart));
    expect(chart.data.lineBarsData.single.spots.length, 3);

    final firstMonth = DateTime(now.year, now.month - 2, 1);
    final title =
        '${_fullMonths[firstMonth.month - 1]} – ${_fullMonths[now.month - 1]} '
        '${now.year} Harcama Trendi';
    expect(find.text(title), findsOneWidget);
  });

  testWidgets('spending trend tooltip reports the real value for a point', (
    tester,
  ) async {
    final now = DateTime.now();
    final prevMonth = DateTime(now.year, now.month - 1, 1);

    await tester.pumpWidget(
      _scope(
        payments: [
          _payment(
            id: 'p1',
            amountPaid: 50,
            paidDate: DateTime(prevMonth.year, prevMonth.month, 15),
          ),
          _payment(
            id: 'p2',
            amountPaid: 100,
            paidDate: DateTime(now.year, now.month, 15),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    final chart = tester.widget<LineChart>(find.byType(LineChart));
    final bar = chart.data.lineBarsData.single;
    final getTooltipItems =
        chart.data.lineTouchData.touchTooltipData.getTooltipItems;

    final fmt = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');

    // Tooltip for the current-month point carries the current month label
    // and the real value stored on the spot.
    final currentItem = getTooltipItems([
      LineBarSpot(bar, 0, bar.spots[1]),
    ]).first;
    expect(currentItem?.text, contains(_shortMonths[now.month - 1]));
    expect(currentItem?.text, contains(fmt.format(100)));

    // Tooltip for the previous-month point carries its own value.
    final prevItem = getTooltipItems([LineBarSpot(bar, 0, bar.spots[0])]).first;
    expect(prevItem?.text, contains(_shortMonths[prevMonth.month - 1]));
    expect(prevItem?.text, contains(fmt.format(50)));
  });

  testWidgets('period filters include records later on the final day', (
    tester,
  ) async {
    final now = DateTime.now();
    final endOfMonth = DateTime(now.year, now.month + 1, 0, 23, 45);
    await tester.pumpWidget(
      _scope(
        payments: [
          _payment(id: 'p-last-day', amountPaid: 275, paidDate: endOfMonth),
        ],
      ),
    );
    await tester.pumpAndSettle();

    final chart = tester.widget<LineChart>(find.byType(LineChart));
    expect(chart.data.lineBarsData.single.spots.last.y, 275);
  });

  testWidgets('a paid bill is counted once through the payments ledger', (
    tester,
  ) async {
    final now = DateTime.now();

    BillModel bill({
      required String id,
      required String category,
      required double amount,
      required String status,
    }) {
      return BillModel(
        id: id,
        userId: 'u1',
        billerName: id,
        category: category,
        amount: amount,
        dueDate: DateTime(now.year, now.month, 10),
        recurrence: 'monthly',
        status: status,
        createdAt: DateTime(now.year, now.month - 2, 1),
      );
    }

    await tester.pumpWidget(
      _scope(
        bills: [
          bill(id: 'b1', category: 'Elektrik', amount: 500, status: 'paid'),
          bill(id: 'b2', category: 'İnternet', amount: 150, status: 'pending'),
        ],
        payments: [
          _payment(
            id: 'p1',
            billId: 'b1',
            amountPaid: 500,
            paidDate: DateTime(now.year, now.month, 15),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // Total = 500 (payment) + 150 (pending) = 650, never 1000 + 150.
    expect(find.text('₺650,00'), findsWidgets);
    expect(find.text('₺1.000,00'), findsNothing);
    expect(find.text('₺1.150,00'), findsNothing);
  });

  testWidgets('subscriptions are counted per covered month in the KPI', (
    tester,
  ) async {
    final now = DateTime.now();
    final subs = [
      SubscriptionModel(
        id: 's1',
        userId: 'u1',
        billId: '',
        serviceName: 'Netflix',
        category: 'Yazılım',
        amount: 100,
        billingCycle: 'monthly',
        isActive: true,
        nextBillingDate: DateTime(now.year, now.month + 1, 1),
        priceHistory: const [],
        createdAt: DateTime(now.year, now.month - 2, 1),
      ),
    ];

    await tester.pumpWidget(_scope(subs: subs));
    await tester.pumpAndSettle();

    // Single month: one share of 100.
    expect(find.text('₺100,00'), findsWidgets);

    await _selectPeriod(tester, 'Son 3 Ay');
    await tester.pumpAndSettle();

    // Three covered months: 3 x 100 = 300.
    expect(find.text('₺300,00'), findsWidgets);
  });

  testWidgets('KPI, category totals and trend use the same aggregation', (
    tester,
  ) async {
    final now = DateTime.now();
    final prevMonth = DateTime(now.year, now.month - 1, 1);

    BillModel bill({
      required String id,
      required String category,
      required double amount,
      required String status,
    }) {
      return BillModel(
        id: id,
        userId: 'u1',
        billerName: id,
        category: category,
        amount: amount,
        dueDate: DateTime(now.year, now.month, 12),
        recurrence: 'monthly',
        status: status,
        createdAt: DateTime(now.year, now.month - 2, 1),
      );
    }

    await tester.pumpWidget(
      _scope(
        bills: [
          bill(id: 'b1', category: 'Elektrik', amount: 250, status: 'paid'),
          bill(id: 'b2', category: 'İnternet', amount: 100, status: 'pending'),
        ],
        payments: [
          _payment(
            id: 'p1',
            billId: 'b1',
            amountPaid: 250,
            paidDate: DateTime(now.year, now.month, 15),
          ),
        ],
        subs: [
          SubscriptionModel(
            id: 's1',
            userId: 'u1',
            billId: '',
            serviceName: 'Spotify',
            category: 'Eğlence',
            amount: 50,
            billingCycle: 'monthly',
            isActive: true,
            nextBillingDate: DateTime(now.year, now.month + 1, 1),
            priceHistory: const [],
            createdAt: DateTime(now.year, now.month - 2, 1),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // Trend (current month point): 250 payment + 100 pending + 50 sub = 400.
    final chart = tester.widget<LineChart>(find.byType(LineChart));
    final spots = chart.data.lineBarsData.single.spots;
    expect(
      spots[0].y,
      prevMonth.month == now.month - 1 ? 50 : closeTo(50, 0.01),
    );
    expect(spots[1].y, 400);

    // KPI total and category breakdown show the same numbers.
    expect(find.text('₺400,00'), findsWidgets);
    expect(find.text('₺250,00'), findsWidgets); // Elektrik (paid via ledger).
    expect(find.text('₺100,00'), findsWidgets); // İnternet (pending).
    expect(find.text('₺50,00'), findsWidgets); // Eğlence (subscription).
  });

  testWidgets('over-budget category is reported unclamped above 100%', (
    tester,
  ) async {
    final now = DateTime.now();

    final bill = BillModel(
      id: 'b1',
      userId: 'u1',
      billerName: 'Market',
      category: 'Market',
      amount: 150,
      dueDate: DateTime(now.year, now.month, 10),
      recurrence: 'monthly',
      status: 'paid',
      createdAt: DateTime(now.year, now.month - 2, 1),
    );
    final budget = BudgetModel(
      id: 'bg1',
      userId: 'u1',
      category: 'Market',
      monthlyLimit: 100,
      month: now.month,
      year: now.year,
    );

    // Wider surface so the category bar header ("₺150,00 / ₺100,00") fits.
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _scope(
        bills: [bill],
        budgets: [budget],
        payments: [
          _payment(
            id: 'p1',
            billId: 'b1',
            amountPaid: 150,
            paidDate: DateTime(now.year, now.month, 15),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // 150 spent vs 100 limit = 150%, reported as-is instead of capping at 100%.
    expect(
      find.textContaining('Market bütçesini %150 aştınız!'),
      findsOneWidget,
    );
  });
}
