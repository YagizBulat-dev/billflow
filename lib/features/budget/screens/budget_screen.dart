import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/models/budget_model.dart';
import '../../../shared/models/bill_model.dart';
import '../../../shared/models/subscription_model.dart';
import '../budget_calculator.dart';

class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key});

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  bool _suggestionVisible = true;
  bool _isApplyingSuggestion = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final budgetsAsync = ref.watch(budgetsProvider);
    final allBudgetsAsync = ref.watch(allBudgetsProvider);
    final billsAsync = ref.watch(billsProvider);
    final subscriptionsAsync = ref.watch(subscriptionsProvider);

    return budgetsAsync.when(
      data: (budgets) => allBudgetsAsync.when(
        data: (allBudgets) => billsAsync.when(
          data: (bills) => subscriptionsAsync.when(
            data: (subscriptions) => _buildContent(
              budgets,
              allBudgets,
              bills,
              subscriptions,
              isDark,
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Hata: $e')),
          ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Hata: $e')),
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Hata: $e')),
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Hata: $e')),
    );
  }

  Widget _buildContent(
    List<BudgetModel> budgets,
    List<BudgetModel> allBudgets,
    List<BillModel> bills,
    List<SubscriptionModel> subscriptions,
    bool isDark,
  ) {
    final now = DateTime.now();
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final daysRemaining = daysInMonth - now.day;

    final totalBudget = budgets.fold<double>(
      0,
      (sum, b) => sum + b.monthlyLimit,
    );

    final paidThisMonth = budgets.fold<double>(
      0,
      (sum, budget) =>
          sum +
          BudgetCalculator.spentFor(
            bills,
            subscriptions,
            budget.category,
            now.month,
            now.year,
          ),
    );

    final usagePercent = totalBudget > 0
        ? (paidThisMonth / totalBudget).clamp(0.0, 1.0)
        : 0.0;
    final remaining = (totalBudget - paidThisMonth).clamp(0.0, totalBudget);
    final dailyLimit = daysRemaining > 0 ? remaining / daysRemaining : 0.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final overview = _buildBudgetOverview(
                budgets,
                bills,
                subscriptions,
                paidThisMonth,
                totalBudget,
                usagePercent,
                daysRemaining,
                dailyLimit,
                isDark,
              );
              final assistant = _buildAiAssistant(
                budgets,
                bills,
                subscriptions,
                isDark,
              );
              if (constraints.maxWidth < 760) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [overview, const SizedBox(height: 20), assistant],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: overview),
                  const SizedBox(width: 20),
                  Expanded(flex: 2, child: assistant),
                ],
              );
            },
          ),
          const SizedBox(height: 32),
          LayoutBuilder(
            builder: (context, constraints) {
              final categories = _buildCategoryBars(
                budgets,
                bills,
                subscriptions,
                isDark,
              );
              final chart = _buildComparisonChart(
                budgets,
                allBudgets,
                bills,
                isDark,
              );
              if (constraints.maxWidth < 760) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [categories, const SizedBox(height: 20), chart],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: categories),
                  const SizedBox(width: 20),
                  Expanded(child: chart),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBudgetOverview(
    List<BudgetModel> budgets,
    List<BillModel> bills,
    List<SubscriptionModel> subscriptions,
    double spent,
    double total,
    double usagePercent,
    int daysRemaining,
    double dailyLimit,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bütçe Kullanımı',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: isDark
                  ? AppColors.onSurfaceDark
                  : AppColors.onSurfaceLight,
            ),
          ),
          const SizedBox(height: 32),
          Center(
            child: SizedBox(
              width: 200,
              height: 200,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (total > 0)
                    Transform.rotate(
                      angle: -1.5708,
                      child: CircularProgressIndicator(
                        value: usagePercent,
                        strokeWidth: 16,
                        backgroundColor: isDark
                            ? AppColors.cardBorderDark
                            : AppColors.cardBorderLight,
                        valueColor: AlwaysStoppedAnimation(
                          usagePercent > 0.8
                              ? AppColors.danger
                              : usagePercent > 0.6
                              ? AppColors.billAmber
                              : AppColors.primaryContainerLight,
                        ),
                        strokeCap: StrokeCap.round,
                      ),
                    )
                  else
                    Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 48,
                      color: isDark
                          ? AppColors.onSurfaceVariantDark
                          : AppColors.onSurfaceVariantLight,
                    ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        total > 0
                            ? NumberFormat.currency(
                                locale: 'tr',
                                symbol: '₺',
                              ).format(spent)
                            : 'Bütçe yok',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          color: isDark
                              ? AppColors.onSurfaceDark
                              : AppColors.onSurfaceLight,
                        ),
                      ),
                      Text(
                        total > 0
                            ? '${NumberFormat.currency(locale: 'tr', symbol: '₺').format(total)} toplam'
                            : 'Bir bütçe tanımlayın',
                        style: TextStyle(
                          fontSize: 14,
                          color: isDark
                              ? AppColors.onSurfaceVariantDark
                              : AppColors.onSurfaceVariantLight,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primaryContainerLight.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  AppIcons.clock,
                  size: 20,
                  color: AppColors.primaryContainerLight,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$daysRemaining gün kaldı',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryContainerLight,
                        ),
                      ),
                      Text(
                        'Günlük limit: ${NumberFormat.currency(locale: 'tr', symbol: '₺').format(dailyLimit)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? AppColors.onSurfaceVariantDark
                              : AppColors.onSurfaceVariantLight,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  _BudgetSuggestion? _buildSuggestion(
    List<BudgetModel> budgets,
    List<BillModel> bills,
    List<SubscriptionModel> subscriptions,
  ) {
    if (budgets.isEmpty) return null;
    final now = DateTime.now();
    BudgetModel? candidate;
    var candidateRatio = -1.0;
    var candidateSpent = 0.0;
    for (final budget in budgets) {
      if (budget.monthlyLimit <= 0) continue;
      final spent = BudgetCalculator.spentFor(
        bills,
        subscriptions,
        budget.category,
        now.month,
        now.year,
      );
      final ratio = spent / budget.monthlyLimit;
      if (ratio > candidateRatio) {
        candidate = budget;
        candidateRatio = ratio;
        candidateSpent = spent;
      }
    }
    if (candidate == null) return null;
    final newLimit = math.max(
      candidate.monthlyLimit * 1.1,
      candidateSpent * 1.05,
    );
    return _BudgetSuggestion(
      budget: candidate,
      spent: candidateSpent,
      newLimit: newLimit,
    );
  }

  Future<void> _applySuggestion(_BudgetSuggestion suggestion) async {
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null || _isApplyingSuggestion) return;
    setState(() => _isApplyingSuggestion = true);
    try {
      await ref
          .read(firestoreServiceProvider)
          .setBudget(
            user.uid,
            BudgetModel(
              id: suggestion.budget.id,
              userId: user.uid,
              category: suggestion.budget.category,
              monthlyLimit: suggestion.newLimit,
              month: suggestion.budget.month,
              year: suggestion.budget.year,
            ),
          );
      if (mounted) setState(() => _suggestionVisible = false);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Bütçe güncellenemedi: $error'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isApplyingSuggestion = false);
    }
  }

  Widget _buildAiAssistant(
    List<BudgetModel> budgets,
    List<BillModel> bills,
    List<SubscriptionModel> subscriptions,
    bool isDark,
  ) {
    final suggestion = _buildSuggestion(budgets, bills, subscriptions);

    final message = suggestion == null
        ? 'Henüz uygulanabilir bir bütçe önerisi bulunmuyor.'
        : '${suggestion.budget.category} kategorisi için ${NumberFormat.currency(locale: 'tr', symbol: '₺').format(suggestion.newLimit)} aylık limit öneriliyor. Mevcut harcama: ${NumberFormat.currency(locale: 'tr', symbol: '₺').format(suggestion.spent)}.';

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.sidebarBg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(AppIcons.sparkles, size: 20, color: AppColors.aiAccent),
              SizedBox(width: 8),
              Text(
                'AI Bütçe Asistanı',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            message,
            style: const TextStyle(
              fontSize: 14,
              color: Colors.white70,
              height: 1.5,
            ),
          ),
          if (_suggestionVisible && suggestion != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isApplyingSuggestion
                        ? null
                        : () => _applySuggestion(suggestion),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryContainerLight,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: _isApplyingSuggestion
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Uygula',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isApplyingSuggestion
                        ? null
                        : () => setState(() => _suggestionVisible = false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white70,
                      side: const BorderSide(color: Colors.white24),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text('Yoksay'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryBars(
    List<BudgetModel> budgets,
    List<BillModel> bills,
    List<SubscriptionModel> subscriptions,
    bool isDark,
  ) {
    final now = DateTime.now();

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Kategori Detayları',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: isDark
                  ? AppColors.onSurfaceDark
                  : AppColors.onSurfaceLight,
            ),
          ),
          const SizedBox(height: 24),
          for (final budget in budgets) ...[
            _categoryBar(budget, bills, subscriptions, now, isDark),
            const SizedBox(height: 20),
          ],
        ],
      ),
    );
  }

  Widget _categoryBar(
    BudgetModel budget,
    List<BillModel> bills,
    List<SubscriptionModel> subscriptions,
    DateTime now,
    bool isDark,
  ) {
    final spent = BudgetCalculator.spentFor(
      bills,
      subscriptions,
      budget.category,
      now.month,
      now.year,
    );

    final percent = budget.monthlyLimit > 0
        ? ((spent / budget.monthlyLimit) * 100).clamp(0, 100).toInt()
        : 0;
    final color = percent > 80
        ? AppColors.danger
        : percent > 60
        ? AppColors.billAmber
        : AppColors.success;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              budget.category,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.onSurfaceDark
                    : AppColors.onSurfaceLight,
              ),
            ),
            Text(
              '$percent%',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isDark
                    ? AppColors.onSurfaceDark
                    : AppColors.onSurfaceLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: percent / 100,
            backgroundColor: isDark
                ? AppColors.cardBorderDark
                : AppColors.cardBorderLight,
            valueColor: AlwaysStoppedAnimation(color),
            minHeight: 8,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${NumberFormat.currency(locale: 'tr', symbol: '₺').format(spent)} / ${NumberFormat.currency(locale: 'tr', symbol: '₺').format(budget.monthlyLimit)}',
          style: TextStyle(
            fontSize: 12,
            color: isDark
                ? AppColors.onSurfaceVariantDark
                : AppColors.onSurfaceVariantLight,
          ),
        ),
      ],
    );
  }

  Widget _buildComparisonChart(
    List<BudgetModel> budgets,
    List<BudgetModel> allBudgets,
    List<BillModel> bills,
    bool isDark,
  ) {
    final now = DateTime.now();

    final months = <String>[];
    final budgetValues = <double>[];
    final actuals = <double>[];
    for (int i = 2; i >= 0; i--) {
      final month = DateTime(now.year, now.month - i, 1);
      months.add(DateFormat('MMM', 'tr').format(month));
      final monthSpent = bills
          .where(
            (b) =>
                b.status == 'paid' &&
                b.dueDate.month == month.month &&
                b.dueDate.year == month.year,
          )
          .fold<double>(0, (sum, b) => sum + b.amount);
      actuals.add(monthSpent / 1000);
      final monthBudget = allBudgets
          .where(
            (budget) =>
                budget.month == month.month && budget.year == month.year,
          )
          .fold<double>(0, (sum, budget) => sum + budget.monthlyLimit);
      final fallbackBudget = budgets.fold<double>(
        0,
        (sum, budget) => sum + budget.monthlyLimit,
      );
      budgetValues.add((monthBudget > 0 ? monthBudget : fallbackBudget) / 1000);
    }

    final maxValue = [...actuals, ...budgetValues].fold<double>(0, math.max);
    final maxY = maxValue > 0 ? maxValue * 1.2 : 20.0;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bütçe vs Gerçek',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: isDark
                  ? AppColors.onSurfaceDark
                  : AppColors.onSurfaceLight,
            ),
          ),
          const SizedBox(height: 32),
          SizedBox(
            height: 220,
            width: double.infinity,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: maxY,
                barTouchData: BarTouchData(
                  enabled: true,
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) =>
                        isDark ? const Color(0xFF1A1C2E) : Colors.white,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final label = rodIndex == 0 ? 'Bütçe' : 'Gerçek';
                      return BarTooltipItem(
                        '$label\n₺${(rod.toY * 1000).toStringAsFixed(2)}',
                        TextStyle(
                          color: isDark
                              ? Colors.white
                              : AppColors.onSurfaceLight,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    },
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= months.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            months[idx],
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? AppColors.onSurfaceVariantDark
                                  : AppColors.onSurfaceVariantLight,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  leftTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                ),
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                barGroups: List.generate(3, (i) {
                  final budgetVal = i < budgetValues.length
                      ? budgetValues[i]
                      : 0.0;
                  final actualVal = i < actuals.length ? actuals[i] : 0.0;
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: budgetVal,
                        color: AppColors.primaryContainerLight.withValues(
                          alpha: 0.3,
                        ),
                        width: 20,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                      ),
                      BarChartRodData(
                        toY: actualVal,
                        color: actualVal > budgetVal
                            ? AppColors.billAmber
                            : AppColors.primaryContainerLight,
                        width: 20,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _legendDot(
                AppColors.primaryContainerLight.withValues(alpha: 0.3),
                'Bütçe',
                isDark,
              ),
              const SizedBox(width: 16),
              _legendDot(AppColors.primaryContainerLight, 'Gerçek', isDark),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label, bool isDark) {
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: isDark
                ? AppColors.onSurfaceVariantDark
                : AppColors.onSurfaceVariantLight,
          ),
        ),
      ],
    );
  }
}

class _BudgetSuggestion {
  final BudgetModel budget;
  final double spent;
  final double newLimit;

  const _BudgetSuggestion({
    required this.budget,
    required this.spent,
    required this.newLimit,
  });
}
