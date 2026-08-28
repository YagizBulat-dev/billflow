import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/models/budget_model.dart';
import '../../../shared/models/bill_model.dart';
import '../../../shared/models/subscription_model.dart';
import '../../budget/budget_calculator.dart';

class BudgetUsageCard extends ConsumerStatefulWidget {
  const BudgetUsageCard({super.key});

  @override
  ConsumerState<BudgetUsageCard> createState() => _BudgetUsageCardState();
}

class _BudgetUsageCardState extends ConsumerState<BudgetUsageCard> {
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final budgetsAsync = ref.watch(budgetsProvider);
    final billsAsync = ref.watch(billsProvider);
    final subscriptionsAsync = ref.watch(subscriptionsProvider);

    return budgetsAsync.when(
      data: (budgets) => billsAsync.when(
        data: (bills) => subscriptionsAsync.when(
          data: (subscriptions) =>
              _buildCard(budgets, bills, subscriptions, isDark),
          loading: () => _loadingCard(isDark),
          error: (e, _) => _errorCard(isDark),
        ),
        loading: () => _loadingCard(isDark),
        error: (e, _) => _errorCard(isDark),
      ),
      loading: () => _loadingCard(isDark),
      error: (e, _) => _errorCard(isDark),
    );
  }

  BoxDecoration _cardDecoration(bool isDark) {
    return BoxDecoration(
      color: isDark ? AppColors.surfaceDark : Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
      ),
    );
  }

  /// Shown only while a provider is actually loading. It replaces the amount,
  /// it never overlays it.
  Widget _loadingCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: _cardDecoration(isDark),
      child: const Center(child: CircularProgressIndicator()),
    );
  }

  /// A calm, explicit error state. Deliberately NOT a spinner: an unresolved
  /// load must never look like an endless loader on top of the amount.
  Widget _errorCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: _cardDecoration(isDark),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(AppIcons.warning, size: 28, color: AppColors.billAmber),
          const SizedBox(height: 12),
          Text(
            'Bütçe verileri yüklenemedi',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: isDark
                  ? AppColors.onSurfaceDark
                  : AppColors.onSurfaceLight,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Bağlantıyı kontrol edip tekrar deneyin.',
            style: TextStyle(
              fontSize: 12,
              color: isDark
                  ? AppColors.onSurfaceVariantDark
                  : AppColors.onSurfaceVariantLight,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(
    List<BudgetModel> budgets,
    List<BillModel> bills,
    List<SubscriptionModel> subscriptions,
    bool isDark,
  ) {
    final now = DateTime.now();
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final daysRemaining = daysInMonth - now.day;

    if (budgets.isEmpty) {
      return _buildEmptyCard(isDark, daysRemaining);
    }

    // Match the budget feature exactly: paid bills of the month plus active
    // subscriptions, aggregated per budget category via BudgetCalculator.
    final totalBudget = budgets.fold<double>(
      0,
      (sum, b) => sum + b.monthlyLimit,
    );
    final spent = budgets.fold<double>(
      0,
      (sum, b) =>
          sum +
          BudgetCalculator.spentFor(
            bills,
            subscriptions,
            b.category,
            now.month,
            now.year,
          ),
    );
    final actualPercent = totalBudget > 0 ? spent / totalBudget * 100 : 0.0;

    final categoryData = budgets.map((b) {
      final catSpent = BudgetCalculator.spentFor(
        bills,
        subscriptions,
        b.category,
        now.month,
        now.year,
      );
      final catPercent = b.monthlyLimit > 0
          ? catSpent / b.monthlyLimit * 100
          : 0.0;
      return _BudgetBarData(
        label: b.category,
        current: catSpent,
        total: b.monthlyLimit,
        progress: b.monthlyLimit > 0
            ? (catSpent / b.monthlyLimit).clamp(0.0, 1.0)
            : 0.0,
        percentLabel: catPercent.toStringAsFixed(0),
        color: _usageColor(catPercent),
      );
    }).toList();

    return _CardFrame(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(isDark, daysRemaining),
          const SizedBox(height: 32),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (totalBudget > 0) ...[
                  Text(
                    '${actualPercent.toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      color: isDark
                          ? AppColors.onSurfaceDark
                          : AppColors.onSurfaceLight,
                      letterSpacing: -0.02,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${NumberFormat.currency(locale: 'tr', symbol: '₺').format(spent)} / ${NumberFormat.currency(locale: 'tr', symbol: '₺').format(totalBudget)}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? AppColors.onSurfaceVariantDark
                          : AppColors.onSurfaceVariantLight,
                      letterSpacing: 0.05,
                    ),
                  ),
                ] else ...[
                  Text(
                    'Bir bütçe tanımlayın',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? AppColors.onSurfaceDark
                          : AppColors.onSurfaceLight,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (categoryData.isNotEmpty) ...[
            const SizedBox(height: 32),
            for (int i = 0; i < categoryData.length; i++) ...[
              if (i > 0) const SizedBox(height: 24),
              _BudgetBarWidget(data: categoryData[i], isDark: isDark),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyCard(bool isDark, int daysRemaining) {
    return _CardFrame(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(isDark, daysRemaining),
          const SizedBox(height: 40),
          Center(
            child: Column(
              children: [
                const Icon(
                  AppIcons.wallet,
                  size: 48,
                  color: AppColors.primaryContainerLight,
                ),
                const SizedBox(height: 12),
                Text(
                  'Henüz bütçe tanımlı değil',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? AppColors.onSurfaceDark
                        : AppColors.onSurfaceLight,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Bütçe ekleyerek harcamalarınızı takip edin.',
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
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildHeader(bool isDark, int daysRemaining) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            'Bütçe Kullanımı',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: isDark
                  ? AppColors.onSurfaceDark
                  : AppColors.onSurfaceLight,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : AppColors.primaryContainerLight.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Icon(
                AppIcons.clock,
                size: 14,
                color: isDark
                    ? Colors.white60
                    : AppColors.primaryContainerLight,
              ),
              const SizedBox(width: 6),
              Text(
                '$daysRemaining gün kaldı',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? Colors.white60
                      : AppColors.primaryContainerLight,
                  letterSpacing: 0.05,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Color _usageColor(double percent) {
    if (percent > 80) return AppColors.danger;
    if (percent > 60) return AppColors.billAmber;
    return AppColors.primaryContainerLight;
  }
}

class _CardFrame extends StatefulWidget {
  final Widget child;
  final bool isDark;

  const _CardFrame({required this.child, required this.isDark});

  @override
  State<_CardFrame> createState() => _CardFrameState();
}

class _CardFrameState extends State<_CardFrame> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final borderColor = _isHovered
        ? (isDark
              ? AppColors.primaryDark.withValues(alpha: 0.4)
              : AppColors.primaryContainerLight.withValues(alpha: 0.4))
        : (isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceDark : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderColor),
          boxShadow: _isHovered
              ? [
                  BoxShadow(
                    color: AppColors.primaryContainerLight.withValues(
                      alpha: isDark ? 0.08 : 0.06,
                    ),
                    blurRadius: 20,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: widget.child,
      ),
    );
  }
}

class _BudgetBarWidget extends StatefulWidget {
  final _BudgetBarData data;
  final bool isDark;
  const _BudgetBarWidget({required this.data, required this.isDark});

  @override
  State<_BudgetBarWidget> createState() => _BudgetBarWidgetState();
}

class _BudgetBarWidgetState extends State<_BudgetBarWidget> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final isDark = widget.isDark;

    final hoverBg = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : AppColors.primaryContainerLight.withValues(alpha: 0.04);
    final labelColor = isDark
        ? (_isHovered ? Colors.white : Colors.white60)
        : (_isHovered
              ? AppColors.onSurfaceLight
              : AppColors.onSurfaceVariantLight);
    final valueColor = isDark
        ? (_isHovered ? Colors.white : Colors.white70)
        : (_isHovered
              ? AppColors.onSurfaceLight
              : AppColors.onSurfaceVariantLight);
    final progressBg = isDark
        ? Colors.white.withValues(alpha: 0.05)
        : AppColors.cardBorderLight;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: _isHovered ? hoverBg : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  flex: 3,
                  child: Text(
                    data.label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: labelColor,
                      fontWeight: _isHovered
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  flex: 4,
                  child: Text(
                    '${NumberFormat.currency(locale: 'tr', symbol: '₺').format(data.current)} / ${NumberFormat.currency(locale: 'tr', symbol: '₺').format(data.total)} (${data.percentLabel}%)',
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: valueColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: _isHovered ? 8 : 6,
                child: LinearProgressIndicator(
                  value: data.progress,
                  backgroundColor: progressBg,
                  valueColor: AlwaysStoppedAnimation(data.color),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BudgetBarData {
  final String label;
  final double current;
  final double total;
  final double progress;
  final String percentLabel;
  final Color color;

  _BudgetBarData({
    required this.label,
    required this.current,
    required this.total,
    required this.progress,
    required this.percentLabel,
    required this.color,
  });
}
