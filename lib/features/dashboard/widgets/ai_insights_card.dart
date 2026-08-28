import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/shared_widgets.dart';
import '../../../shared/providers/providers.dart';

class AiInsightsCard extends ConsumerWidget {
  const AiInsightsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final billsAsync = ref.watch(billsProvider);

    return billsAsync.when(
      data: (bills) => _AiInsightsCardContent(bills: bills),
      loading: () => _loadingCard(context),
      error: (e, _) => Center(child: Text('Hata: $e')),
    );
  }

  Widget _loadingCard(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
        ),
      ),
      child: const Center(child: CircularProgressIndicator()),
    );
  }
}

class _AiInsightsCardContent extends StatefulWidget {
  final List bills;
  const _AiInsightsCardContent({required this.bills});

  @override
  State<_AiInsightsCardContent> createState() => _AiInsightsCardContentState();
}

class _AiInsightsCardContentState extends State<_AiInsightsCardContent> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bills = widget.bills;

    final now = DateTime.now();
    final overdueBills = bills.where((b) => b.status == 'overdue').toList();
    final pendingBills = bills
        .where((b) => b.status == 'pending' && b.dueDate.isAfter(now))
        .toList();
    final totalAmount = bills.fold<double>(0, (s, b) => s + b.amount);

    final insights = <Map<String, String>>[];

    if (overdueBills.isNotEmpty) {
      insights.add({
        'label': 'GEÇİKME RİSKİ',
        'labelColor': 'amber',
        'description':
            '${overdueBills.first.billerName} faturanız için son 48 saat. Otomatik ödeme talimatı eksik.',
        'action': 'Görüntüle',
        'route': '/bills',
      });
    }

    if (pendingBills.isNotEmpty) {
      final nextBill = pendingBills.first;
      final daysUntil = nextBill.dueDate.difference(now).inDays;
      insights.add({
        'label': 'YAKLAŞAN ÖDEME',
        'labelColor': 'primary',
        'description':
            '${nextBill.billerName} faturanız ${daysUntil == 0 ? 'bugün' : '$daysUntil gün sonra'} vadesi dolacak.',
        'action': 'İncele',
        'route': '/payments',
      });
    }

    insights.add({
      'label': 'TAHMİN',
      'labelColor': 'secondary',
      'description':
          'Toplam yükümlülükleriniz ${bills.length} fatura, ₺${totalAmount.toStringAsFixed(0)}.',
      'action': 'Detay Gör',
      'route': '/reports',
    });

    if (insights.isEmpty) {
      insights.add({
        'label': 'BİLGİ',
        'labelColor': 'primary',
        'description':
            'Henüz fatura bulunmuyor. Fatura ekleyerek AI içgörülerini keşfedin.',
        'action': 'Başla',
      });
    }

    final badgeCount = insights.length;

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
          border: Border.all(
            color: _isHovered
                ? (isDark
                      ? AppColors.primaryDark.withValues(alpha: 0.4)
                      : AppColors.primaryContainerLight.withValues(alpha: 0.4))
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title: 'AI İçgörleri', badge: '$badgeCount YENİ'),
            const SizedBox(height: 32),
            Row(
              children: [
                for (int i = 0; i < insights.length && i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 32),
                  Expanded(
                    child: _InsightItem(
                      label: insights[i]['label']!,
                      labelColor: insights[i]['labelColor'] == 'amber'
                          ? AppColors.billAmber
                          : insights[i]['labelColor'] == 'secondary'
                          ? AppColors.secondaryLight
                          : isDark
                          ? AppColors.onSurfaceVariantDark
                          : AppColors.onSurfaceVariantLight,
                      description: insights[i]['description']!,
                      actionText: insights[i]['action']!,
                      onTap: () => context.go(insights[i]['route']!),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 32),
            Container(
              decoration: BoxDecoration(
                color: isDark ? AppColors.surfaceDark : const Color(0xFFF9F9FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? AppColors.cardBorderDark
                      : AppColors.cardBorderLight,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: 'Finansmanınla ilgili bir şey sor...',
                        hintStyle: TextStyle(
                          color: isDark
                              ? AppColors.onSurfaceVariantDark
                              : AppColors.onSurfaceVariantLight,
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 16,
                        ),
                      ),
                      onSubmitted: (v) => context.go('/ai-assistant'),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: ElevatedButton(
                      onPressed: () => context.go('/ai-assistant'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryContainerLight,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        'Sor',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InsightItem extends StatefulWidget {
  final String label;
  final Color labelColor;
  final String description;
  final String actionText;
  final VoidCallback? onTap;

  const _InsightItem({
    required this.label,
    required this.labelColor,
    required this.description,
    required this.actionText,
    this.onTap,
  });

  @override
  State<_InsightItem> createState() => _InsightItemState();
}

class _InsightItemState extends State<_InsightItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: widget.onTap,
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDark : const Color(0xFFF9F9FF),
            borderRadius: BorderRadius.circular(16),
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
                      blurRadius: 16,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.1,
                  color: widget.labelColor,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                widget.description,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: isDark
                      ? AppColors.onSurfaceDark
                      : AppColors.onSurfaceLight,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    widget.actionText,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryContainerLight,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    AppIcons.arrowRight,
                    size: 16,
                    color: AppColors.primaryContainerLight,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
