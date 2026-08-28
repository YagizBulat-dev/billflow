import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/models/bill_model.dart';
import '../widgets/bill_list_item.dart';
import '../widgets/bill_detail_panel.dart';
import '../widgets/add_bill_form.dart';
import '../widgets/bank_sync_modal.dart';

class BillsScreen extends ConsumerStatefulWidget {
  const BillsScreen({super.key});

  @override
  ConsumerState<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends ConsumerState<BillsScreen> {
  int selectedFilter = 0;
  bool showDetailPanel = false;
  bool showAddForm = false;
  BillModel? selectedBill;
  int selectedSort = 0;
  bool showBankSync = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final billsAsync = ref.watch(billsProvider);

    return Stack(
      children: [
        Row(
          children: [
            Expanded(
              child: billsAsync.when(
                data: (bills) => SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildStatCards(bills, isDark),
                      const SizedBox(height: 24),
                      _buildFilterBar(isDark),
                      const SizedBox(height: 24),
                      _buildBillsTable(bills, isDark),
                    ],
                  ),
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Hata: $e')),
              ),
            ),
            if (showDetailPanel && selectedBill != null) ...[
              BillDetailPanel(
                bill: selectedBill!,
                onClose: () => setState(() {
                  showDetailPanel = false;
                  selectedBill = null;
                }),
              ),
            ],
          ],
        ),
        if (showAddForm)
          Positioned.fill(
            child: Container(
              color: Colors.black54,
              child: Center(
                child: AddBillForm(
                  onClose: () => setState(() => showAddForm = false),
                ),
              ),
            ),
          ),
        if (showBankSync)
          BankSyncModal(onClose: () => setState(() => showBankSync = false)),
      ],
    );
  }

  Widget _buildStatCards(List<BillModel> bills, bool isDark) {
    final now = DateTime.now();
    final activeBills = bills.where((b) => b.status != 'paid').length;
    final dueThisMonth = bills
        .where(
          (b) =>
              b.status != 'paid' &&
              b.dueDate.month == now.month &&
              b.dueDate.year == now.year,
        )
        .fold<double>(0, (sum, b) => sum + b.amount);
    final overdueCount = bills.where((b) => b.status == 'overdue').length;

    return Row(
      children: [
        _statCard(
          'Toplam Aktif Fatura',
          '$activeBills',
          Icons.receipt_long,
          AppColors.primaryContainerLight,
          isDark,
        ),
        const SizedBox(width: 20),
        _statCard(
          'Bu Ay Vadesi Gelen',
          NumberFormat.currency(locale: 'tr', symbol: '₺').format(dueThisMonth),
          Icons.calendar_today,
          AppColors.billAmber,
          isDark,
        ),
        const SizedBox(width: 20),
        _statCard(
          'Geciken',
          '$overdueCount',
          Icons.warning,
          AppColors.danger,
          isDark,
        ),
      ],
    );
  }

  Widget _statCard(
    String title,
    String value,
    IconData icon,
    Color color,
    bool isDark,
  ) {
    return Expanded(
      child: _StatCardWidget(
        title: title,
        value: value,
        icon: icon,
        color: color,
        isDark: isDark,
      ),
    );
  }

  Widget _buildFilterBar(bool isDark) {
    final filters = ['Tümü', 'Vadesi Yaklaşan', 'Ödendi', 'Gecikmiş'];

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: List.generate(filters.length, (i) {
            final isSelected = selectedFilter == i;
            return Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ElevatedButton(
                onPressed: () => setState(() => selectedFilter = i),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isSelected
                      ? AppColors.primaryContainerLight
                      : (isDark ? AppColors.surfaceDark : Colors.white),
                  foregroundColor: isSelected
                      ? Colors.white
                      : (isDark
                            ? AppColors.onSurfaceVariantDark
                            : AppColors.onSurfaceVariantLight),
                  side: BorderSide(
                    color: isSelected
                        ? AppColors.primaryContainerLight
                        : (isDark
                              ? AppColors.cardBorderDark
                              : AppColors.cardBorderLight),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                child: Text(
                  filters[i],
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            );
          }),
        ),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: () {
                showMenu<int>(
                  context: context,
                  position: RelativeRect.fromLTRB(
                    MediaQuery.of(context).size.width - 200,
                    kToolbarHeight + 100,
                    MediaQuery.of(context).size.width,
                    kToolbarHeight + 300,
                  ),
                  items: const [
                    PopupMenuItem(value: 0, child: Text('Vade Tarihi')),
                    PopupMenuItem(value: 1, child: Text('Tutar (Artan)')),
                    PopupMenuItem(value: 2, child: Text('Tutar (Azalan)')),
                    PopupMenuItem(value: 3, child: Text('Fatura Adı')),
                  ],
                ).then((value) {
                  if (value != null) setState(() => selectedSort = value);
                });
              },
              icon: const Icon(AppIcons.arrowUpDown, size: 18),
              label: const Text('Sırala'),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: () => setState(() => showBankSync = true),
              icon: const Icon(AppIcons.plug, size: 18),
              label: const Text('Kurumları Senkronize Et'),
            ),
            const SizedBox(width: 12),
            ElevatedButton.icon(
              onPressed: () => setState(() => showAddForm = true),
              icon: const Icon(AppIcons.plus, size: 18),
              label: const Text('Yeni Fatura Ekle'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryContainerLight,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBillsTable(List<BillModel> bills, bool isDark) {
    List<BillModel> filtered;
    switch (selectedFilter) {
      case 1:
        filtered = bills.where((b) => b.status == 'pending').toList();
        break;
      case 2:
        filtered = bills.where((b) => b.status == 'paid').toList();
        break;
      case 3:
        filtered = bills.where((b) => b.status == 'overdue').toList();
        break;
      default:
        filtered = bills;
    }

    switch (selectedSort) {
      case 1:
        filtered.sort((a, b) => a.amount.compareTo(b.amount));
        break;
      case 2:
        filtered.sort((a, b) => b.amount.compareTo(a.amount));
        break;
      case 3:
        filtered.sort((a, b) => a.billerName.compareTo(b.billerName));
        break;
      default:
        filtered.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    }

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : const Color(0xFFF1F3FF),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    'FATURA KURUMU',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.05,
                      color: isDark
                          ? AppColors.onSurfaceVariantDark
                          : AppColors.onSurfaceVariantLight,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'VADE TARİHİ',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.05,
                      color: isDark
                          ? AppColors.onSurfaceVariantDark
                          : AppColors.onSurfaceVariantLight,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    'DURUM',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.05,
                      color: isDark
                          ? AppColors.onSurfaceVariantDark
                          : AppColors.onSurfaceVariantLight,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    'TUTAR',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.05,
                      color: isDark
                          ? AppColors.onSurfaceVariantDark
                          : AppColors.onSurfaceVariantLight,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    'DOLULUK',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.05,
                      color: isDark
                          ? AppColors.onSurfaceVariantDark
                          : AppColors.onSurfaceVariantLight,
                    ),
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
          ),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'Bu kategoride fatura bulunamadı.',
                style: TextStyle(
                  color: isDark
                      ? AppColors.onSurfaceVariantDark
                      : AppColors.onSurfaceVariantLight,
                ),
              ),
            )
          else
            for (final bill in filtered)
              BillListItem(
                bill: bill,
                onTap: () => setState(() {
                  showDetailPanel = true;
                  selectedBill = bill;
                }),
              ),
        ],
      ),
    );
  }
}

class _StatCardWidget extends StatefulWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final bool isDark;

  const _StatCardWidget({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.isDark,
  });

  @override
  State<_StatCardWidget> createState() => _StatCardWidgetState();
}

class _StatCardWidgetState extends State<_StatCardWidget> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceDark : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _isHovered
                ? widget.color.withValues(alpha: 0.4)
                : (isDark
                      ? AppColors.cardBorderDark
                      : AppColors.cardBorderLight),
          ),
          boxShadow: _isHovered
              ? [
                  BoxShadow(
                    color: widget.color.withValues(alpha: 0.08),
                    blurRadius: 20,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title.toUpperCase(),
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
                  widget.value,
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    color: widget.color,
                  ),
                ),
              ],
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: _isHovered
                    ? widget.color.withValues(alpha: 0.2)
                    : widget.color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(widget.icon, color: widget.color, size: 24),
            ),
          ],
        ),
      ),
    );
  }
}
