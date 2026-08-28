import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/shared_widgets.dart';
import '../../../shared/models/bill_model.dart';

class BillListItem extends StatefulWidget {
  final BillModel bill;
  final VoidCallback? onTap;

  const BillListItem({super.key, required this.bill, this.onTap});

  @override
  State<BillListItem> createState() => _BillListItemState();
}

class _BillListItemState extends State<BillListItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bill = widget.bill;
    final statusColor = _getStatusColor(bill.status, isDark);
    final now = DateTime.now();
    final daysUntilDue = bill.dueDate.difference(now).inDays;
    final progress = bill.status == 'paid'
        ? 1.0
        : bill.status == 'overdue'
        ? 1.0
        : (1 - (daysUntilDue / 30)).clamp(0.0, 1.0);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: BoxDecoration(
            color: _isHovered
                ? (isDark
                      ? AppColors.primaryContainerLight.withValues(alpha: 0.06)
                      : AppColors.primaryContainerLight.withValues(alpha: 0.04))
                : Colors.transparent,
            border: Border(
              bottom: BorderSide(
                color: _isHovered
                    ? AppColors.primaryContainerLight.withValues(alpha: 0.2)
                    : (isDark
                          ? AppColors.cardBorderDark
                          : AppColors.cardBorderLight),
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: _isHovered
                            ? AppColors.primaryContainerLight.withValues(
                                alpha: 0.15,
                              )
                            : (isDark
                                  ? AppColors.surfaceDark
                                  : const Color(0xFFF1F3FF)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        _getCategoryIcon(bill.category),
                        color: _isHovered
                            ? (isDark
                                  ? AppColors.primaryDark
                                  : AppColors.primaryContainerLight)
                            : (isDark
                                  ? AppColors.primaryDark
                                  : AppColors.primaryContainerLight),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          bill.billerName,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _isHovered
                                ? (isDark
                                      ? Colors.white
                                      : AppColors.primaryContainerLight)
                                : (isDark
                                      ? AppColors.onSurfaceDark
                                      : AppColors.onSurfaceLight),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _isHovered
                                ? AppColors.primaryContainerLight.withValues(
                                    alpha: 0.1,
                                  )
                                : (isDark
                                      ? AppColors.surfaceDark
                                      : const Color(0xFFF1F3FF)),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            bill.category,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: _isHovered
                                  ? (isDark
                                        ? AppColors.primaryDark
                                        : AppColors.primaryContainerLight)
                                  : (isDark
                                        ? AppColors.onSurfaceVariantDark
                                        : AppColors.onSurfaceVariantLight),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Row(
                  children: [
                    Icon(
                      AppIcons.calendar,
                      size: 18,
                      color: isDark
                          ? AppColors.onSurfaceVariantDark
                          : AppColors.onSurfaceVariantLight,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      DateFormat('d MMM yyyy', 'tr').format(bill.dueDate),
                      style: TextStyle(
                        fontSize: 14,
                        color: isDark
                            ? AppColors.onSurfaceVariantDark
                            : AppColors.onSurfaceVariantLight,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: StatusBadge(
                    label: _getStatusText(bill),
                    color: statusColor,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  NumberFormat.currency(
                    locale: 'tr',
                    symbol: '₺',
                  ).format(bill.amount),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 3,
                      backgroundColor: isDark
                          ? AppColors.cardBorderDark
                          : AppColors.cardBorderLight,
                      valueColor: AlwaysStoppedAnimation(statusColor),
                      strokeCap: StrokeCap.round,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 48,
                child: IconButton(
                  icon: const Icon(AppIcons.moreVertical, size: 20),
                  onPressed: () {},
                  color: isDark
                      ? AppColors.onSurfaceVariantDark
                      : AppColors.onSurfaceVariantLight,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _getStatusText(BillModel bill) {
    final now = DateTime.now();
    final daysUntilDue = bill.dueDate.difference(now).inDays;
    switch (bill.status) {
      case 'paid':
        return 'Ödendi';
      case 'overdue':
        return '${-daysUntilDue} gün gecikti';
      case 'pending':
        if (daysUntilDue < 0) return 'Gecikmiş';
        if (daysUntilDue == 0) return 'Bugün';
        if (daysUntilDue == 1) return 'Yarın';
        return '$daysUntilDue gün kaldı';
      default:
        return bill.status;
    }
  }

  Color _getStatusColor(String status, bool isDark) {
    switch (status) {
      case 'paid':
        return isDark ? AppColors.primaryDark : AppColors.primaryContainerLight;
      case 'overdue':
        return AppColors.danger;
      case 'pending':
        return AppColors.billAmber;
      default:
        return isDark
            ? AppColors.onSurfaceVariantDark
            : AppColors.onSurfaceVariantLight;
    }
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Elektrik':
        return AppIcons.zap;
      case 'İnternet':
        return AppIcons.wifi;
      case 'Kira':
        return AppIcons.home;
      case 'Su':
        return AppIcons.droplets;
      case 'Doğalgaz':
        return AppIcons.zap;
      case 'Sigorta':
        return AppIcons.shield;
      case 'Telefon':
        return AppIcons.smartphone;
      case 'Market':
        return AppIcons.store;
      case 'Ulaşım':
        return AppIcons.car;
      case 'Eğitim':
        return AppIcons.description;
      case 'Sağlık':
        return AppIcons.shieldCheck;
      case 'Eğlence':
        return AppIcons.play;
      case 'Yazılım':
        return AppIcons.monitor;
      default:
        return AppIcons.receipt;
    }
  }
}
