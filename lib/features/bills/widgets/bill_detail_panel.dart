import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/bill_model.dart';
import '../../../shared/providers/providers.dart';

class BillDetailPanel extends ConsumerStatefulWidget {
  final BillModel bill;
  final VoidCallback onClose;

  const BillDetailPanel({super.key, required this.bill, required this.onClose});

  @override
  ConsumerState<BillDetailPanel> createState() => _BillDetailPanelState();
}

class _BillDetailPanelState extends ConsumerState<BillDetailPanel> {
  late String _currentStatus;

  @override
  void initState() {
    super.initState();
    _currentStatus = widget.bill.status;
  }

  @override
  void didUpdateWidget(covariant BillDetailPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bill.id != widget.bill.id) {
      _currentStatus = widget.bill.status;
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

  String _getStatusText(String status, DateTime dueDate) {
    final now = DateTime.now();
    final daysUntilDue = dueDate.difference(now).inDays;
    switch (status) {
      case 'paid':
        return 'Ödendi';
      case 'overdue':
        if (daysUntilDue < 0) return '${-daysUntilDue} gün gecikti';
        return 'Gecikmiş';
      case 'pending':
        if (daysUntilDue < 0) return 'Gecikmiş';
        if (daysUntilDue == 0) return 'Bugün';
        if (daysUntilDue == 1) return 'Yarın';
        return '$daysUntilDue gün kaldı';
      default:
        return status;
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'paid':
        return AppColors.success;
      case 'overdue':
        return AppColors.danger;
      case 'pending':
        return AppColors.billAmber;
      default:
        return Theme.of(context).brightness == Brightness.dark
            ? AppColors.onSurfaceVariantDark
            : AppColors.onSurfaceVariantLight;
    }
  }

  String _getRecurrenceText(String recurrence) {
    switch (recurrence) {
      case 'monthly':
        return 'Aylık';
      case 'yearly':
        return 'Yıllık';
      case 'one-time':
        return 'Tek Seferlik';
      default:
        return recurrence;
    }
  }

  Future<void> _markAsPaid() async {
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null) return;

    final updatedBill = widget.bill.copyWith(status: 'paid');
    await ref.read(firestoreServiceProvider).updateBill(user.uid, updatedBill);

    if (mounted) {
      setState(() => _currentStatus = 'paid');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${widget.bill.billerName} ödendi olarak işaretlendi'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
    }
  }

  Future<void> _setReminder() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.bill.dueDate.isAfter(now)
          ? widget.bill.dueDate
          : now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(
              context,
            ).colorScheme.copyWith(primary: AppColors.primaryContainerLight),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      final user = ref.read(currentUserProvider).valueOrNull;
      if (user != null) {
        final note =
            'Hatırlatıcı: ${DateFormat('d MMMM yyyy', 'tr').format(picked)}';
        final updatedBill = widget.bill.copyWith(notes: note);
        await ref
            .read(firestoreServiceProvider)
            .updateBill(user.uid, updatedBill);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Hatırlatıcı ayarlandı: ${DateFormat('d MMMM yyyy', 'tr').format(picked)}',
            ),
            backgroundColor: AppColors.primaryContainerLight,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bill = widget.bill;
    final statusColor = _getStatusColor(_currentStatus);
    final fmt = NumberFormat.currency(locale: 'tr', symbol: '₺');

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
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Fatura Detayı',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? AppColors.onSurfaceDark
                        : AppColors.onSurfaceLight,
                  ),
                ),
                IconButton(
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
                      _getCategoryIcon(bill.category),
                      size: 36,
                      color: AppColors.primaryContainerLight,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    bill.billerName,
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
                    '${bill.category} - ${_getRecurrenceText(bill.recurrence)}',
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
                          'TOPLAM TUTAR',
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
                          fmt.format(bill.amount),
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
                          label: 'VADE TARİHİ',
                          value: DateFormat(
                            'd MMM yyyy',
                            'tr',
                          ).format(bill.dueDate),
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _DetailCardWidget(
                          label: 'DURUM',
                          value: _getStatusText(_currentStatus, bill.dueDate),
                          isDark: isDark,
                          valueColor: statusColor,
                        ),
                      ),
                    ],
                  ),
                  if (bill.notes.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Notlar',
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
                      child: Text(
                        bill.notes,
                        style: TextStyle(
                          fontSize: 14,
                          fontStyle: FontStyle.italic,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? AppColors.onSurfaceVariantDark
                              : AppColors.onSurfaceVariantLight,
                          height: 1.5,
                        ),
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
            child: Column(
              children: [
                if (_currentStatus != 'paid')
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _markAsPaid,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryContainerLight,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Şimdi Öde',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                if (_currentStatus != 'paid') const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _setReminder,
                    icon: const Icon(AppIcons.bell, size: 16),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    label: const Text(
                      'Hatırlatıcı Ayarla',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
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
