import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../widgets/metric_card_row.dart';
import '../widgets/ai_insights_card.dart';
import '../widgets/payment_trend_chart.dart';
import '../widgets/budget_usage_card.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const MetricCardRow(),
          const SizedBox(height: 32),
          const AiInsightsCard(),
          const SizedBox(height: 32),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(flex: 6, child: PaymentTrendChart()),
              const SizedBox(width: 20),
              const Expanded(flex: 4, child: BudgetUsageCard()),
            ],
          ),
        ],
      ),
    );
  }
}
