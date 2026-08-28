import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/models/bill_model.dart';

class PaymentTrendChart extends ConsumerStatefulWidget {
  const PaymentTrendChart({super.key});

  @override
  ConsumerState<PaymentTrendChart> createState() => _PaymentTrendChartState();
}

class _PaymentTrendChartState extends ConsumerState<PaymentTrendChart> {
  int selectedPeriod = 0;
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final billsAsync = ref.watch(billsProvider);

    return billsAsync.when(
      data: (bills) => MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDark : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _isHovered
                  ? (isDark
                        ? AppColors.primaryDark.withValues(alpha: 0.4)
                        : AppColors.primaryContainerLight.withValues(
                            alpha: 0.4,
                          ))
                  : (isDark
                        ? AppColors.cardBorderDark
                        : AppColors.cardBorderLight),
            ),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: AppColors.primaryContainerLight.withValues(
                        alpha: 0.06,
                      ),
                      blurRadius: 20,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: _buildChart(bills, isDark),
          ),
        ),
      ),
      loading: () => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceDark : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? AppColors.cardBorderDark
                : AppColors.cardBorderLight,
          ),
        ),
        child: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Center(child: Text('Hata: $e')),
    );
  }

  Widget _buildChart(List<BillModel> bills, bool isDark) {
    const allMonths = [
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
    final now = DateTime.now();

    if (selectedPeriod == 2) {
      return _buildMonthView(bills, isDark, now);
    }

    List<int> monthsToShow;
    if (selectedPeriod == 0) {
      monthsToShow = List.generate(12, (i) => i);
    } else {
      final quarterStart = ((now.month - 1) ~/ 3) * 3;
      monthsToShow = [quarterStart, quarterStart + 1, quarterStart + 2];
    }

    final paidByMonth = List<double>.filled(12, 0);
    final pendingByMonth = List<double>.filled(12, 0);

    for (final bill in bills) {
      if (bill.dueDate.year == now.year) {
        final monthIdx = bill.dueDate.month - 1;
        final amountInThousands = bill.amount / 1000;
        if (bill.status == 'paid') {
          paidByMonth[monthIdx] += amountInThousands;
        } else {
          pendingByMonth[monthIdx] += amountInThousands;
        }
      }
    }

    double maxY = 10;
    for (final i in monthsToShow) {
      final total = paidByMonth[i] + pendingByMonth[i];
      if (total > maxY) maxY = total;
    }
    maxY = (maxY * 1.2).ceilToDouble();

    final filteredMonths = monthsToShow.map((i) => allMonths[i]).toList();

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Ödeme Takvimi',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? AppColors.onSurfaceDark
                      : AppColors.onSurfaceLight,
                ),
              ),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.surfaceDark
                      : const Color(0xFFF6F7F9),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isDark
                        ? AppColors.cardBorderDark
                        : AppColors.cardBorderLight,
                  ),
                ),
                child: Row(
                  children: [
                    _periodButton('Yıl', 0),
                    _periodButton('Çeyrek', 1),
                    _periodButton('Ay', 2),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),
          SizedBox(
            height: 256,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: maxY,
                barTouchData: BarTouchData(
                  enabled: true,
                  handleBuiltInTouches: true,
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipItem: (group, groupIdx, rod, rodIdx) {
                      final monthIdx = monthsToShow[group.x];
                      final totalValue =
                          paidByMonth[monthIdx] + pendingByMonth[monthIdx];
                      final paidValue = paidByMonth[monthIdx];
                      final allMonths = [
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
                      return BarTooltipItem(
                        '${allMonths[monthIdx]}\n',
                        const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                        children: [
                          TextSpan(
                            text:
                                'Ödenen: ₺${(paidValue * 1000).toStringAsFixed(0)}\n',
                            style: TextStyle(
                              color: AppColors.success.withValues(alpha: 0.9),
                              fontSize: 11,
                            ),
                          ),
                          TextSpan(
                            text:
                                'Toplam: ₺${(totalValue * 1000).toStringAsFixed(0)}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                        ],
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
                        if (idx < 0 || idx >= filteredMonths.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            filteredMonths[idx],
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? AppColors.onSurfaceVariantDark
                                  : AppColors.onSurfaceVariantLight,
                            ),
                          ),
                        );
                      },
                      reservedSize: 36,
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
                barGroups: List.generate(monthsToShow.length, (i) {
                  final monthIdx = monthsToShow[i];
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: paidByMonth[monthIdx],
                        color: AppColors.success.withValues(alpha: 0.25),
                        width: 12,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(3),
                        ),
                      ),
                      BarChartRodData(
                        toY: paidByMonth[monthIdx] + pendingByMonth[monthIdx],
                        color: AppColors.success,
                        width: 12,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(3),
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
              _legendDot(AppColors.success, 'Ödenen'),
              const SizedBox(width: 24),
              _legendDot(AppColors.success.withValues(alpha: 0.25), 'Bekleyen'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMonthView(List<BillModel> bills, bool isDark, DateTime now) {
    final monthBills = bills
        .where(
          (b) => b.dueDate.month == now.month && b.dueDate.year == now.year,
        )
        .toList();

    final catTotals = <String, double>{};
    for (final b in monthBills) {
      catTotals[b.category] = (catTotals[b.category] ?? 0) + b.amount;
    }

    final sortedCats = catTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = catTotals.values.fold<double>(0, (s, v) => s + v);

    final catColors = {
      'Kira': AppColors.primaryContainerLight,
      'Elektrik': AppColors.billAmber,
      'Su': AppColors.info,
      'İnternet': AppColors.secondaryLight,
      'Market': AppColors.success,
      'Doğalgaz': AppColors.warning,
      'Sigorta': AppColors.aiAccent,
      'Telefon': const Color(0xFF3B82F6),
      'Ulaşım': const Color(0xFFEC4899),
      'Eğitim': const Color(0xFF8B5CF6),
      'Sağlık': const Color(0xFF14B8A6),
      'Eğlence': AppColors.danger,
      'Yazılım': const Color(0xFF6366F1),
    };

    final defaultColors = [
      AppColors.primaryContainerLight,
      AppColors.billAmber,
      AppColors.aiAccent,
      AppColors.success,
      AppColors.info,
      AppColors.danger,
    ];

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Ödeme Takvimi',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? AppColors.onSurfaceDark
                      : AppColors.onSurfaceLight,
                ),
              ),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.surfaceDark
                      : const Color(0xFFF6F7F9),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isDark
                        ? AppColors.cardBorderDark
                        : AppColors.cardBorderLight,
                  ),
                ),
                child: Row(
                  children: [
                    _periodButton('Yıl', 0),
                    _periodButton('Çeyrek', 1),
                    _periodButton('Ay', 2),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${_getMonthName(now.month)} ${now.year} - Kategorilere Göre',
            style: TextStyle(
              fontSize: 13,
              color: isDark
                  ? AppColors.onSurfaceVariantDark
                  : AppColors.onSurfaceVariantLight,
            ),
          ),
          const SizedBox(height: 24),
          if (sortedCats.isEmpty)
            SizedBox(
              height: 256,
              child: Center(
                child: Text(
                  'Bu ay henüz fatura bulunmuyor',
                  style: TextStyle(
                    color: isDark
                        ? AppColors.onSurfaceVariantDark
                        : AppColors.onSurfaceVariantLight,
                  ),
                ),
              ),
            )
          else
            SizedBox(
              height: 256,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  maxY: (sortedCats.first.value / 1000 * 1.2).ceilToDouble(),
                  barTouchData: BarTouchData(
                    enabled: true,
                    handleBuiltInTouches: true,
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipItem: (group, groupIdx, rod, rodIdx) {
                        final cat = sortedCats[group.x];
                        final percent = total > 0
                            ? (cat.value / total * 100).toStringAsFixed(0)
                            : '0';
                        return BarTooltipItem(
                          '${cat.key}\n',
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                          children: [
                            TextSpan(
                              text: '₺${cat.value.toStringAsFixed(0)}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                              ),
                            ),
                            TextSpan(
                              text: '  (%$percent)',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.6),
                                fontSize: 11,
                              ),
                            ),
                          ],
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
                          if (idx < 0 || idx >= sortedCats.length) {
                            return const SizedBox.shrink();
                          }
                          final name = sortedCats[idx].key;
                          final shortName = name.length > 6
                              ? name.substring(0, 6)
                              : name;
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              shortName,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? AppColors.onSurfaceVariantDark
                                    : AppColors.onSurfaceVariantLight,
                              ),
                            ),
                          );
                        },
                        reservedSize: 36,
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
                  barGroups: List.generate(sortedCats.length, (i) {
                    final entry = sortedCats[i];
                    final color =
                        catColors[entry.key] ??
                        defaultColors[i % defaultColors.length];
                    return BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: entry.value / 1000,
                          color: color,
                          width: 20,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              for (int i = 0; i < sortedCats.length; i++)
                _legendDot(
                  catColors[sortedCats[i].key] ??
                      defaultColors[i % defaultColors.length],
                  '${sortedCats[i].key} (₺${sortedCats[i].value.toStringAsFixed(0)})',
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _getMonthName(int month) {
    const months = [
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
    return months[month - 1];
  }

  Widget _periodButton(String label, int index) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSelected = selectedPeriod == index;
    return GestureDetector(
      onTap: () => setState(() => selectedPeriod = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? AppColors.surfaceDark : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 4,
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: isSelected
                ? AppColors.primaryContainerLight
                : (isDark
                      ? AppColors.onSurfaceVariantDark
                      : AppColors.onSurfaceVariantLight),
          ),
        ),
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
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
            fontWeight: FontWeight.w500,
            color: isDark
                ? AppColors.onSurfaceVariantDark
                : AppColors.onSurfaceVariantLight,
          ),
        ),
      ],
    );
  }
}
