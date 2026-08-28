import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/subscription_model.dart';
import '../subscription_actions.dart';

/// Right-side detail panel for a subscription, modeled on the bill detail
/// panel. Provides "Cancel Subscription" (with confirmation, reusing the
/// shared cancellation path) for active subscriptions and "Reactivate" for
/// cancelled ones.
class SubscriptionDetailPanel extends ConsumerStatefulWidget {
  final SubscriptionModel sub;
  final String userId;
  final VoidCallback onClose;

  const SubscriptionDetailPanel({
    super.key,
    required this.sub,
    required this.userId,
    required this.onClose,
  });

  @override
  ConsumerState<SubscriptionDetailPanel> createState() =>
      _SubscriptionDetailPanelState();
}

class _SubscriptionDetailPanelState
    extends ConsumerState<SubscriptionDetailPanel> {
  Future<void> _cancel() async {
    final cancelled = await cancelSubscriptionWithConfirmation(
      context: context,
      ref: ref,
      userId: widget.userId,
      sub: widget.sub,
    );
    if (!cancelled || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${widget.sub.serviceName} aboneliği iptal edildi'),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  Future<void> _reactivate() async {
    final reactivated = await reactivateSubscription(
      ref: ref,
      userId: widget.userId,
      sub: widget.sub,
    );
    if (!mounted) return;
    if (!reactivated) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Abonelik güncellenemedi')));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${widget.sub.serviceName} aboneliği yeniden aktif'),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  String _getCycleText(String billingCycle) {
    return billingCycle == 'yearly' ? 'Yıllık' : 'Aylık';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = widget.sub;
    final fmt = NumberFormat.currency(locale: 'tr', symbol: '₺');
    final hasPriceIncrease =
        sub.priceHistory.length >= 2 &&
        sub.priceHistory.last > sub.priceHistory[sub.priceHistory.length - 2];

    return Container(
      width: 360,
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        border: Border(
          left: BorderSide(
            color: isDark
                ? AppColors.cardBorderDark
                : AppColors.cardBorderLight,
          ),
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: isDark
                      ? AppColors.cardBorderDark
                      : AppColors.cardBorderLight,
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Abonelik Detayı',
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
                IconButton(
                  constraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 40,
                  ),
                  padding: EdgeInsets.zero,
                  icon: const Icon(AppIcons.x, size: 20),
                  onPressed: widget.onClose,
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.surfaceDark
                          : const Color(0xFFF1F3FF),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      AppIcons.play,
                      size: 36,
                      color: AppColors.primaryContainerLight,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    sub.serviceName,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? AppColors.onSurfaceDark
                          : AppColors.onSurfaceLight,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${sub.category} · ${_getCycleText(sub.billingCycle)}',
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark
                          ? AppColors.onSurfaceVariantDark
                          : AppColors.onSurfaceVariantLight,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.surfaceDark
                          : const Color(0xFFF1F3FF),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'AYLIK MALİYET',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.05,
                            color: isDark
                                ? AppColors.onSurfaceVariantDark
                                : AppColors.onSurfaceVariantLight,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          fmt.format(
                            sub.billingCycle == 'yearly'
                                ? sub.amount / 12
                                : sub.amount,
                          ),
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryContainerLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: _DetailCardWidget(
                          label: 'ÖDEME DÖNGÜSÜ',
                          value: _getCycleText(sub.billingCycle),
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _DetailCardWidget(
                          label: 'DURUM',
                          value: sub.isActive ? 'Aktif' : 'İptal Edildi',
                          isDark: isDark,
                          valueColor: sub.isActive
                              ? AppColors.success
                              : AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _DetailCardWidget(
                          label: 'SONRAKİ ÖDEME',
                          value: DateFormat(
                            'd MMM yyyy',
                            'tr',
                          ).format(sub.nextBillingDate),
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _DetailCardWidget(
                          label: 'ABONE OLUNAN',
                          value: DateFormat(
                            'd MMM yyyy',
                            'tr',
                          ).format(sub.createdAt),
                          isDark: isDark,
                        ),
                      ),
                    ],
                  ),
                  if (sub.priceHistory.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Fiyat Geçmişi',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? AppColors.onSurfaceDark
                              : AppColors.onSurfaceLight,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.surfaceDark
                            : const Color(0xFFF6F7F9),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark
                              ? AppColors.cardBorderDark
                              : AppColors.cardBorderLight,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            hasPriceIncrease
                                ? AppIcons.alertTriangle
                                : AppIcons.checkCircle,
                            size: 16,
                            color: hasPriceIncrease
                                ? AppColors.billAmber
                                : AppColors.success,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              hasPriceIncrease
                                  ? 'Fiyat artışı tespit edildi: ${fmt.format(sub.priceHistory.first)} → ${fmt.format(sub.priceHistory.last)}'
                                  : 'Fiyat stabil: ${fmt.format(sub.priceHistory.last)}',
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark
                                    ? AppColors.onSurfaceVariantDark
                                    : AppColors.onSurfaceVariantLight,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: isDark
                      ? AppColors.cardBorderDark
                      : AppColors.cardBorderLight,
                ),
              ),
            ),
            child: sub.isActive
                ? SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _cancel,
                      icon: const Icon(AppIcons.eyeOff, size: 16),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.danger,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      label: const Text(
                        'Aboneliği İptal Et',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  )
                : SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _reactivate,
                      icon: const Icon(AppIcons.checkCircle, size: 16),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      label: const Text(
                        'Yeniden Aktifleştir',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _DetailCardWidget extends StatefulWidget {
  final String label;
  final String value;
  final bool isDark;
  final Color? valueColor;

  const _DetailCardWidget({
    required this.label,
    required this.value,
    required this.isDark,
    this.valueColor,
  });

  @override
  State<_DetailCardWidget> createState() => _DetailCardWidgetState();
}

class _DetailCardWidgetState extends State<_DetailCardWidget> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final accentColor = widget.valueColor ?? AppColors.primaryContainerLight;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceDark : const Color(0xFFF6F7F9),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _isHovered
                ? accentColor.withValues(alpha: 0.4)
                : (isDark
                      ? AppColors.cardBorderDark
                      : AppColors.cardBorderLight),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _isHovered
                    ? accentColor
                    : (isDark
                          ? AppColors.onSurfaceVariantDark
                          : AppColors.onSurfaceVariantLight),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color:
                    widget.valueColor ??
                    (isDark
                        ? AppColors.onSurfaceDark
                        : AppColors.onSurfaceLight),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
