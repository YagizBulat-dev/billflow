import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/models/models.dart';

enum _Period { thisMonth, last3, last6, thisYear, lastYear, custom }

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  _Period _selectedPeriod = _Period.thisMonth;
  DateTime? _customStart;
  DateTime? _customEnd;

  String get _periodLabel {
    switch (_selectedPeriod) {
      case _Period.thisMonth:
        return 'Bu Ay';
      case _Period.last3:
        return 'Son 3 Ay';
      case _Period.last6:
        return 'Son 6 Ay';
      case _Period.thisYear:
        return 'Bu Yıl';
      case _Period.lastYear:
        return 'Geçen Yıl';
      case _Period.custom:
        if (_customStart != null && _customEnd != null) {
          final fmt = DateFormat('MMM yyyy', 'tr_TR');
          return '${fmt.format(_customStart!)} – ${fmt.format(_customEnd!)}';
        }
        return 'Özel Aralık';
    }
  }

  ({DateTime start, DateTime end}) _getDateRange() {
    final now = DateTime.now();
    switch (_selectedPeriod) {
      case _Period.thisMonth:
        return (
          start: DateTime(now.year, now.month, 1),
          end: DateTime(now.year, now.month + 1, 0),
        );
      case _Period.last3:
        return (
          start: DateTime(now.year, now.month - 2, 1),
          end: DateTime(now.year, now.month + 1, 0),
        );
      case _Period.last6:
        return (
          start: DateTime(now.year, now.month - 5, 1),
          end: DateTime(now.year, now.month + 1, 0),
        );
      case _Period.thisYear:
        return (
          start: DateTime(now.year, 1, 1),
          end: DateTime(now.year, 12, 31),
        );
      case _Period.lastYear:
        return (
          start: DateTime(now.year - 1, 1, 1),
          end: DateTime(now.year - 1, 12, 31),
        );
      case _Period.custom:
        if (_customStart != null && _customEnd != null) {
          return (start: _customStart!, end: _customEnd!);
        }
        return (
          start: DateTime(now.year, now.month, 1),
          end: DateTime(now.year, now.month + 1, 0),
        );
    }
  }

  bool _isInPeriod(DateTime date, ({DateTime start, DateTime end}) range) {
    // The range end is stored at midnight on the final day. Treat it as an
    // inclusive calendar date so records later that day are not dropped.
    final endExclusive = range.end.add(const Duration(days: 1));
    return !date.isBefore(range.start) && date.isBefore(endExclusive);
  }

  /// Range covered by the spending trend chart.
  ///
  /// Every period maps 1:1 to the report filter range, except the single-month
  /// period: a one-point monthly trend is not informative, so the chart shows a
  /// short context range covering the previous and the current month (e.g.
  /// "Eylül – Ekim") instead of the whole year.
  ({DateTime start, DateTime end}) _getChartDateRange() {
    final range = _getDateRange();
    if (_selectedPeriod == _Period.thisMonth) {
      return (
        start: DateTime(range.start.year, range.start.month - 1, 1),
        end: range.end,
      );
    }
    return range;
  }

  /// Number of calendar months covered by [range] (inclusive).
  int _monthCount(({DateTime start, DateTime end}) range) {
    return (range.end.year * 12 + range.end.month) -
        (range.start.year * 12 + range.start.month) +
        1;
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final firstDate = DateTime(now.year - 5, 1);
    final lastDate = DateTime(now.year, now.month + 1, 0);

    final start = await showDatePicker(
      context: context,
      initialDate: _customStart ?? DateTime(now.year, now.month, 1),
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: 'BAŞLANGIÇ AYI',
    );
    if (start == null || !mounted) return;

    final end = await showDatePicker(
      context: context,
      initialDate: _customEnd ?? now,
      firstDate: start,
      lastDate: lastDate,
      helpText: 'BİTİŞ AYI',
    );
    if (end == null || !mounted) return;

    setState(() {
      _selectedPeriod = _Period.custom;
      _customStart = DateTime(start.year, start.month, 1);
      _customEnd = DateTime(end.year, end.month + 1, 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final billsAsync = ref.watch(billsProvider);
    final subsAsync = ref.watch(subscriptionsProvider);
    final budgetsAsync = ref.watch(budgetsProvider);
    final paymentsAsync = ref.watch(paymentsProvider);

    return billsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Hata: $e')),
      data: (bills) => subsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Hata: $e')),
        data: (subs) => budgetsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Hata: $e')),
          data: (budgets) => paymentsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Hata: $e')),
            data: (payments) =>
                _buildContent(context, isDark, bills, subs, budgets, payments),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    bool isDark,
    List<BillModel> bills,
    List<SubscriptionModel> subs,
    List<BudgetModel> budgets,
    List<PaymentModel> payments,
  ) {
    final now = DateTime.now();
    final range = _getDateRange();
    final chartRange = _getChartDateRange();
    final fmt = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');

    final filteredBills = bills
        .where((b) => _isInPeriod(b.dueDate, range))
        .toList();
    final filteredPayments = payments
        .where((p) => _isInPeriod(p.paidDate, range))
        .toList();

    final paidBills = filteredBills.where((b) => b.status == 'paid').toList();
    final pendingBills = filteredBills
        .where((b) => b.status == 'pending')
        .toList();
    final overdueBills = filteredBills
        .where((b) => b.status == 'overdue')
        .toList();

    // Paid amounts are counted from the payments ledger (paidDate +
    // amountPaid) so a paid bill is never double-counted through its
    // dueDate/amount as well.
    final billById = {for (final b in bills) b.id: b};
    final totalPaidAmount = filteredPayments.fold<double>(
      0,
      (s, p) => s + p.amountPaid,
    );
    final totalPendingAmount = pendingBills.fold<double>(
      0,
      (s, b) => s + b.amount,
    );
    final totalOverdueAmount = overdueBills.fold<double>(
      0,
      (s, b) => s + b.amount,
    );

    // Subscriptions contribute one monthly share per covered month, matching
    // how the trend chart spreads them over the period.
    final monthCount = _monthCount(range);
    final monthlySubCost = subs.where((s) => s.isActive).fold<double>(0, (
      s,
      sub,
    ) {
      return s + (sub.billingCycle == 'yearly' ? sub.amount / 12 : sub.amount);
    });
    final subscriptionTotal = monthlySubCost * monthCount;

    final totalSpending =
        totalPaidAmount +
        totalPendingAmount +
        totalOverdueAmount +
        subscriptionTotal;
    final avgBill = filteredPayments.isNotEmpty
        ? totalPaidAmount / filteredPayments.length
        : 0.0;

    // Category totals mirror the spending totals: paid amounts land on the
    // category of the bill they settled, outstanding bills on their own
    // category, and subscriptions spread across every covered month.
    final catMap = <String, double>{};
    void addToCategory(String category, double amount) {
      catMap[category] = (catMap[category] ?? 0) + amount;
    }

    for (final p in filteredPayments) {
      addToCategory(billById[p.billId]?.category ?? 'Diğer', p.amountPaid);
    }
    for (final b in filteredBills.where((b) => b.status != 'paid')) {
      addToCategory(b.category, b.amount);
    }
    for (final s in subs.where((s) => s.isActive)) {
      final monthly = s.billingCycle == 'yearly' ? s.amount / 12 : s.amount;
      addToCategory(s.category, monthly * monthCount);
    }
    String topCat = 'Yok';
    double topCatAmount = 0;
    catMap.forEach((cat, amt) {
      if (amt > topCatAmount) {
        topCatAmount = amt;
        topCat = cat;
      }
    });

    final totalBudget = budgets.fold<double>(0, (s, b) => s + b.monthlyLimit);
    final savingsRate = totalBudget > 0
        ? ((totalBudget - totalSpending) / totalBudget * 100).clamp(0.0, 100.0)
        : 0.0;

    final trendPoints = _computeTrendPoints(bills, subs, payments, chartRange);
    final maxY = trendPoints.fold<double>(
      0,
      (max, point) => point.total > max ? point.total : max,
    );

    final catColors = [
      AppColors.primaryContainerLight,
      AppColors.billAmber,
      AppColors.aiAccent,
      AppColors.success,
      AppColors.danger,
      AppColors.info,
    ];
    final catEntries = catMap.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // Compare paid amounts against the equally-long period right before the
    // selected one, so the delta always uses the payments ledger too.
    final prevRangeStart = DateTime(
      range.start.year,
      range.start.month - monthCount,
      1,
    );
    final prevRangeEnd = DateTime(range.start.year, range.start.month, 0);
    final prevPaidTotal = payments
        .where(
          (p) => _isInPeriod(p.paidDate, (
            start: prevRangeStart,
            end: prevRangeEnd,
          )),
        )
        .fold<double>(0, (s, p) => s + p.amountPaid);
    final monthOverMonthChange = prevPaidTotal > 0
        ? ((totalPaidAmount - prevPaidTotal) / prevPaidTotal * 100)
        : 0.0;

    final upcomingBills = bills.where((b) {
      final diff = b.dueDate.difference(now).inDays;
      return diff >= 0 && diff <= 7 && b.status == 'pending';
    }).toList();

    final budgetMap = <String, double>{};
    for (final b in budgets) {
      budgetMap[b.category] = b.monthlyLimit;
    }

    final paidCount = filteredPayments.length;
    final creditCardCount = filteredPayments
        .where((p) => p.method == 'credit_card')
        .length;
    final bankTransferCount = filteredPayments
        .where((p) => p.method == 'bank_transfer')
        .length;

    final subRatio = totalSpending > 0
        ? (subscriptionTotal / totalSpending * 100)
        : 0.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(isDark),
          const SizedBox(height: 24),
          _buildKpiRow(
            isDark,
            fmt,
            totalSpending,
            avgBill,
            topCat,
            savingsRate,
          ),
          const SizedBox(height: 32),
          _buildSpendingTrend(isDark, trendPoints, maxY),
          const SizedBox(height: 32),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildCategoryBreakdown(
                  isDark,
                  catEntries,
                  catColors,
                  budgetMap,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: _AiSummaryWidget(
                  isDark: isDark,
                  periodLabel: _periodLabel,
                  bills: filteredBills,
                  paidBills: paidBills,
                  pendingBills: pendingBills,
                  overdueBills: overdueBills,
                  subs: subs,
                  totalSpending: totalSpending,
                  savingsRate: savingsRate,
                  monthOverMonthChange: monthOverMonthChange,
                  topCat: topCat,
                  topCatAmount: topCatAmount,
                  upcomingBills: upcomingBills,
                  catEntries: catEntries,
                  budgetMap: budgetMap,
                  creditCardCount: creditCardCount,
                  bankTransferCount: bankTransferCount,
                  paidCount: paidCount,
                  subRatio: subRatio,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    return Row(
      children: [
        Text(
          'Raporlar & Analiz',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: isDark ? AppColors.onSurfaceDark : AppColors.onSurfaceLight,
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDark : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark
                  ? AppColors.cardBorderDark
                  : AppColors.cardBorderLight,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<_Period>(
              value: _selectedPeriod,
              isDense: true,
              dropdownColor: isDark ? AppColors.surfaceDark : Colors.white,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: isDark
                    ? AppColors.onSurfaceDark
                    : AppColors.onSurfaceLight,
              ),
              icon: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: isDark
                    ? AppColors.onSurfaceVariantDark
                    : AppColors.onSurfaceVariantLight,
              ),
              items: const [
                DropdownMenuItem(
                  value: _Period.thisMonth,
                  child: Text('Bu Ay'),
                ),
                DropdownMenuItem(value: _Period.last3, child: Text('Son 3 Ay')),
                DropdownMenuItem(value: _Period.last6, child: Text('Son 6 Ay')),
                DropdownMenuItem(
                  value: _Period.thisYear,
                  child: Text('Bu Yıl'),
                ),
                DropdownMenuItem(
                  value: _Period.lastYear,
                  child: Text('Geçen Yıl'),
                ),
                DropdownMenuItem(
                  value: _Period.custom,
                  child: Text('Özel Aralık'),
                ),
              ],
              onChanged: (value) {
                if (value == null) return;
                if (value == _Period.custom) {
                  _pickCustomRange();
                } else {
                  setState(() => _selectedPeriod = value);
                }
              },
            ),
          ),
        ),
      ],
    );
  }

  /// Monthly spending totals for every month touched by [range].
  ///
  /// Keeps the report's existing aggregation (paid payments + outstanding
  /// bills + active subscriptions) but buckets it over the months the current
  /// filter actually covers, so the chart's labels and values follow the
  /// selected period.
  List<({DateTime month, double total})> _computeTrendPoints(
    List<BillModel> bills,
    List<SubscriptionModel> subs,
    List<PaymentModel> payments,
    ({DateTime start, DateTime end}) range,
  ) {
    final months = <DateTime>[];
    var cursor = DateTime(range.start.year, range.start.month, 1);
    final lastMonth = DateTime(range.end.year, range.end.month, 1);
    while (!cursor.isAfter(lastMonth)) {
      months.add(cursor);
      cursor = DateTime(cursor.year, cursor.month + 1, 1);
    }

    final totals = List<double>.filled(months.length, 0);

    int monthIndex(DateTime date) {
      for (var i = 0; i < months.length; i++) {
        if (months[i].year == date.year && months[i].month == date.month) {
          return i;
        }
      }
      return -1;
    }

    for (final p in payments) {
      final idx = monthIndex(p.paidDate);
      if (idx >= 0) totals[idx] += p.amountPaid;
    }

    for (final b in bills.where((b) => b.status != 'paid')) {
      final idx = monthIndex(b.dueDate);
      if (idx >= 0) totals[idx] += b.amount;
    }

    for (final s in subs.where((s) => s.isActive)) {
      final monthly = s.billingCycle == 'yearly' ? s.amount / 12 : s.amount;
      for (var i = 0; i < totals.length; i++) {
        totals[i] += monthly;
      }
    }

    return [
      for (var i = 0; i < months.length; i++)
        (month: months[i], total: totals[i]),
    ];
  }

  Widget _buildKpiRow(
    bool isDark,
    NumberFormat fmt,
    double total,
    double avg,
    String topCat,
    double savings,
  ) {
    return Row(
      children: [
        _kpiCard(
          'Toplam Harcama',
          fmt.format(total),
          AppColors.primaryContainerLight,
          isDark,
        ),
        const SizedBox(width: 20),
        _kpiCard(
          'Ortalama Fatura',
          fmt.format(avg),
          AppColors.aiAccent,
          isDark,
        ),
        const SizedBox(width: 20),
        _kpiCard('En Çok Kategori', topCat, AppColors.billAmber, isDark),
        const SizedBox(width: 20),
        _kpiCard(
          'Tasarruf Oranı',
          '%${savings.toStringAsFixed(1)}',
          AppColors.success,
          isDark,
        ),
      ],
    );
  }

  Widget _kpiCard(String title, String value, Color color, bool isDark) {
    return Expanded(
      child: _KpiCardWidget(
        title: title,
        value: value,
        color: color,
        isDark: isDark,
      ),
    );
  }

  Widget _buildSpendingTrend(
    bool isDark,
    List<({DateTime month, double total})> points,
    double maxY,
  ) {
    const shortMonths = [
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
    const fullMonths = [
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
    final fmt = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');

    final spots = <FlSpot>[
      for (var i = 0; i < points.length; i++)
        FlSpot(i.toDouble(), points[i].total),
    ];
    final labels = <String>[
      for (final point in points) shortMonths[point.month.month - 1],
    ];

    final String title;
    if (points.isEmpty) {
      title = 'Harcama Trendi';
    } else if (points.length >= 12 &&
        points.first.month.month == 1 &&
        points.last.month.month == 12) {
      title = '${points.first.month.year} Harcama Trendi';
    } else {
      final start = points.first.month;
      final end = points.last.month;
      title =
          '${fullMonths[start.month - 1]} – ${fullMonths[end.month - 1]} ${end.year} Harcama Trendi';
    }

    final double interval = maxY > 0 ? (maxY / 4).ceilToDouble() : 10;
    final tooltipBg = isDark ? const Color(0xFF1A1C2E) : Colors.white;
    final tooltipTextColor = isDark ? Colors.white : AppColors.onSurfaceLight;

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
            title,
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
            height: 250,
            child: LineChart(
              LineChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: interval,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: isDark
                        ? AppColors.cardBorderDark
                        : AppColors.cardBorderLight,
                    strokeWidth: 1,
                  ),
                ),
                lineTouchData: LineTouchData(
                  enabled: true,
                  handleBuiltInTouches: true,
                  touchSpotThreshold: 24,
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => tooltipBg,
                    tooltipRoundedRadius: 10,
                    tooltipBorder: BorderSide(
                      color: isDark
                          ? AppColors.cardBorderDark
                          : AppColors.cardBorderLight,
                    ),
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        final idx = spot.x.toInt();
                        final value = idx >= 0 && idx < points.length
                            ? points[idx].total
                            : spot.y;
                        final monthName = idx >= 0 && idx < labels.length
                            ? labels[idx]
                            : '';
                        return LineTooltipItem(
                          '$monthName\n${fmt.format(value)}',
                          TextStyle(
                            color: tooltipTextColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      }).toList();
                    },
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      // One label per monthly point: with short ranges the
                      // default auto-interval would emit fractional x values.
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= labels.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            labels[idx],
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
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: AppColors.primaryContainerLight,
                    barWidth: 3,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, bar, index) {
                        final idx = spot.x.toInt();
                        final value = idx >= 0 && idx < points.length
                            ? points[idx].total
                            : spot.y;
                        return _PriceDotPainter(
                          price: fmt.format(value),
                          color: bar.color!,
                          textColor: isDark
                              ? AppColors.onSurfaceDark
                              : AppColors.onSurfaceLight,
                        );
                      },
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      color: AppColors.primaryContainerLight.withValues(
                        alpha: 0.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryBreakdown(
    bool isDark,
    List<MapEntry<String, double>> catEntries,
    List<Color> colors,
    Map<String, double> budgetMap,
  ) {
    return _CategoryBreakdownWidget(
      isDark: isDark,
      catEntries: catEntries,
      colors: colors,
      budgetMap: budgetMap,
    );
  }
}

class _KpiCardWidget extends StatefulWidget {
  final String title;
  final String value;
  final Color color;
  final bool isDark;
  const _KpiCardWidget({
    required this.title,
    required this.value,
    required this.color,
    required this.isDark,
  });
  @override
  State<_KpiCardWidget> createState() => _KpiCardWidgetState();
}

class _KpiCardWidgetState extends State<_KpiCardWidget> {
  bool _isHovered = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.ease,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: _isHovered
              ? (widget.isDark
                    ? const Color(0xFF252530)
                    : const Color(0xFFF2F3F8))
              : (widget.isDark ? AppColors.surfaceDark : Colors.white),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _isHovered
                ? widget.color.withValues(alpha: 0.3)
                : (widget.isDark
                      ? AppColors.cardBorderDark
                      : AppColors.cardBorderLight),
          ),
          boxShadow: _isHovered
              ? [
                  BoxShadow(
                    color: widget.color.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title.toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.05,
                color: widget.isDark
                    ? AppColors.onSurfaceVariantDark
                    : AppColors.onSurfaceVariantLight,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              widget.value,
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w700,
                color: widget.color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AiSummaryWidget extends StatefulWidget {
  final bool isDark;
  final String periodLabel;
  final List<BillModel> bills;
  final List<BillModel> paidBills;
  final List<BillModel> pendingBills;
  final List<BillModel> overdueBills;
  final List<SubscriptionModel> subs;
  final double totalSpending;
  final double savingsRate;
  final double monthOverMonthChange;
  final String topCat;
  final double topCatAmount;
  final List<BillModel> upcomingBills;
  final List<MapEntry<String, double>> catEntries;
  final Map<String, double> budgetMap;
  final int creditCardCount;
  final int bankTransferCount;
  final int paidCount;
  final double subRatio;

  const _AiSummaryWidget({
    required this.isDark,
    required this.periodLabel,
    required this.bills,
    required this.paidBills,
    required this.pendingBills,
    required this.overdueBills,
    required this.subs,
    required this.totalSpending,
    required this.savingsRate,
    required this.monthOverMonthChange,
    required this.topCat,
    required this.topCatAmount,
    required this.upcomingBills,
    required this.catEntries,
    required this.budgetMap,
    required this.creditCardCount,
    required this.bankTransferCount,
    required this.paidCount,
    required this.subRatio,
  });

  @override
  State<_AiSummaryWidget> createState() => _AiSummaryWidgetState();
}

class _AiSummaryWidgetState extends State<_AiSummaryWidget> {
  bool _isHovered = false;

  String _buildSummary() {
    final fmt = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');
    final parts = <String>[];

    parts.add(
      '${widget.periodLabel} döneminde toplam ${fmt.format(widget.totalSpending)} harcama yaptınız.',
    );

    if (widget.monthOverMonthChange > 0) {
      parts.add(
        'Bir önceki döneme göre %${widget.monthOverMonthChange.toStringAsFixed(1)} daha fazla harcadınız.',
      );
    } else if (widget.monthOverMonthChange < 0) {
      parts.add(
        'Bir önceki döneme göre %${widget.monthOverMonthChange.abs().toStringAsFixed(1)} daha az harcadınız. Bu iyi bir gidişat!',
      );
    }

    if (widget.overdueBills.isNotEmpty) {
      final overdueTotal = widget.overdueBills.fold<double>(
        0,
        (s, b) => s + b.amount,
      );
      parts.add(
        '${widget.overdueBills.length} adet gecikmiş fatura bulunuyor ve toplam ${fmt.format(overdueTotal)} borç altındasınız.',
      );
    }

    if (widget.pendingBills.isNotEmpty) {
      final pendingTotal = widget.pendingBills.fold<double>(
        0,
        (s, b) => s + b.amount,
      );
      parts.add(
        '${widget.pendingBills.length} adet bekleyen fatura var, toplam ${fmt.format(pendingTotal)}.',
      );
    }

    if (widget.catEntries.isNotEmpty) {
      final top3 = widget.catEntries.take(3).toList();
      final top3Names = top3.map((e) => e.key).join(', ');
      parts.add('En çok harcama yapılan kategoriler: $top3Names.');
    }

    if (widget.topCat != 'Yok') {
      parts.add(
        '${widget.topCat} kategorisine ${fmt.format(widget.topCatAmount)} harcadınız.',
      );
    }

    if (widget.subs.where((s) => s.isActive).isNotEmpty) {
      final activeSubs = widget.subs.where((s) => s.isActive).length;
      parts.add(
        '$activeSubs aktif aboneliğiniz var, toplam harcamalarınızın %${widget.subRatio.toStringAsFixed(1)} kadarı aboneliklere gidiyor.',
      );
    }

    for (final entry in widget.catEntries) {
      final budget = widget.budgetMap[entry.key];
      if (budget != null && budget > 0) {
        // Use the real percentage before any clamping so the "aştınız" branch
        // fires (and reports) values above 100% instead of capping at 100.
        final usage = entry.value / budget * 100;
        if (usage > 100) {
          parts.add(
            '${entry.key} bütçesini %${usage.toStringAsFixed(0)} aştınız!',
          );
        } else if (usage > 80) {
          parts.add(
            '${entry.key} bütçesinin %${usage.toStringAsFixed(0)}\'ini kullandınız, dikkatli olun.',
          );
        }
      }
    }

    if (widget.creditCardCount > 0 || widget.bankTransferCount > 0) {
      final ccPercent = widget.paidCount > 0
          ? (widget.creditCardCount / widget.paidCount * 100).toStringAsFixed(0)
          : '0';
      parts.add('Ödemelerinizin %$ccPercent\'i kredi kartıyla yapılmış.');
    }

    if (widget.upcomingBills.isNotEmpty) {
      final upcomingTotal = widget.upcomingBills.fold<double>(
        0,
        (s, b) => s + b.amount,
      );
      parts.add(
        'Önümüzdeki 7 gün içinde ${widget.upcomingBills.length} fatura vadesi dolacak, toplam ${fmt.format(upcomingTotal)}.',
      );
    }

    if (widget.savingsRate < 10) {
      parts.add(
        'Tasarruf oranınız düşük (%${widget.savingsRate.toStringAsFixed(1)}), harcamalarınızı gözden geçirmenizi öneririm.',
      );
    } else if (widget.savingsRate > 30) {
      parts.add(
        'Tasarruf oranınız mükemmel (%${widget.savingsRate.toStringAsFixed(1)})!',
      );
    }

    return parts.join(' ');
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.ease,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: _isHovered ? const Color(0xFF1F2236) : AppColors.sidebarBg,
          borderRadius: BorderRadius.circular(20),
          boxShadow: _isHovered
              ? [
                  BoxShadow(
                    color: AppColors.aiAccent.withValues(alpha: 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  AppIcons.sparkles,
                  size: 20,
                  color: AppColors.aiAccent,
                ),
                const SizedBox(width: 8),
                const Text(
                  'AI Rapor Özeti',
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
              _buildSummary(),
              style: const TextStyle(
                fontSize: 14,
                color: Colors.white70,
                height: 1.6,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryBreakdownWidget extends StatefulWidget {
  final bool isDark;
  final List<MapEntry<String, double>> catEntries;
  final List<Color> colors;
  final Map<String, double> budgetMap;
  const _CategoryBreakdownWidget({
    required this.isDark,
    required this.catEntries,
    required this.colors,
    required this.budgetMap,
  });
  @override
  State<_CategoryBreakdownWidget> createState() =>
      _CategoryBreakdownWidgetState();
}

class _CategoryBreakdownWidgetState extends State<_CategoryBreakdownWidget> {
  bool _isHovered = false;
  @override
  Widget build(BuildContext context) {
    final total = widget.catEntries.fold<double>(0, (s, e) => s + e.value);
    final fmt = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.ease,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: _isHovered
              ? (widget.isDark
                    ? const Color(0xFF252530)
                    : const Color(0xFFF2F3F8))
              : (widget.isDark ? AppColors.surfaceDark : Colors.white),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _isHovered
                ? AppColors.primaryContainerLight.withValues(alpha: 0.2)
                : (widget.isDark
                      ? AppColors.cardBorderDark
                      : AppColors.cardBorderLight),
          ),
          boxShadow: _isHovered
              ? [
                  BoxShadow(
                    color: AppColors.primaryContainerLight.withValues(
                      alpha: 0.06,
                    ),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Kategori Harcaması',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: widget.isDark
                    ? AppColors.onSurfaceDark
                    : AppColors.onSurfaceLight,
              ),
            ),
            const SizedBox(height: 24),
            if (widget.catEntries.isEmpty)
              Text(
                'Veri yok',
                style: TextStyle(
                  color: widget.isDark
                      ? AppColors.onSurfaceVariantDark
                      : AppColors.onSurfaceVariantLight,
                ),
              )
            else
              for (int i = 0; i < widget.catEntries.length; i++) ...[
                _buildCategoryBar(
                  widget.catEntries[i].key,
                  fmt.format(widget.catEntries[i].value),
                  total > 0 ? widget.catEntries[i].value / total : 0,
                  widget.colors[i % widget.colors.length],
                  widget.isDark,
                  widget.budgetMap[widget.catEntries[i].key],
                ),
                if (i < widget.catEntries.length - 1)
                  const SizedBox(height: 16),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryBar(
    String name,
    String amount,
    double percent,
    Color color,
    bool isDark,
    double? budget,
  ) {
    final budgetText = budget != null
        ? ' / ${NumberFormat.currency(locale: 'tr_TR', symbol: '₺').format(budget)}'
        : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              name,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.onSurfaceDark
                    : AppColors.onSurfaceLight,
              ),
            ),
            Text(
              '$amount$budgetText',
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
            value: percent.clamp(0.0, 1.0),
            backgroundColor: isDark
                ? AppColors.cardBorderDark
                : AppColors.cardBorderLight,
            valueColor: AlwaysStoppedAnimation(color),
            minHeight: 8,
          ),
        ),
      ],
    );
  }
}

class _PriceDotPainter extends FlDotPainter {
  _PriceDotPainter({
    required this.price,
    required this.color,
    required this.textColor,
  });

  final String price;
  final Color color;
  final Color textColor;

  @override
  void draw(Canvas canvas, FlSpot spot, Offset offsetInCanvas) {
    final dotPaint = Paint()..color = color;
    canvas.drawCircle(offsetInCanvas, 4, dotPaint);

    final textPainter = TextPainter(
      text: TextSpan(
        text: price,
        style: TextStyle(
          color: textColor,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(
        offsetInCanvas.dx - textPainter.width / 2,
        offsetInCanvas.dy - textPainter.height - 8,
      ),
    );
  }

  @override
  Size getSize(FlSpot spot) => const Size(8, 8);

  @override
  Color get mainColor => color;

  @override
  FlDotPainter lerp(FlDotPainter a, FlDotPainter b, double t) {
    if (a is! _PriceDotPainter || b is! _PriceDotPainter) {
      return b;
    }
    return _PriceDotPainter(
      price: b.price,
      color: Color.lerp(a.color, b.color, t)!,
      textColor: Color.lerp(a.textColor, b.textColor, t)!,
    );
  }

  @override
  List<Object?> get props => [price, color, textColor];
}
