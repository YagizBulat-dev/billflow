import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/bill_model.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/services/bank_sync_service.dart';

enum _SyncStage { scanning, results, success }

class BankSyncModal extends ConsumerStatefulWidget {
  final VoidCallback onClose;
  const BankSyncModal({super.key, required this.onClose});
  @override
  ConsumerState<BankSyncModal> createState() => _BankSyncModalState();
}

class _BankSyncModalState extends ConsumerState<BankSyncModal>
    with SingleTickerProviderStateMixin {
  _SyncStage _stage = _SyncStage.scanning;
  List<BillModel> _syncedBills = [];
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _startScanning();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _startScanning() async {
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null) {
      widget.onClose();
      return;
    }
    final bills = BankSyncService.getSyncedBills(user.uid);
    if (!mounted) return;
    setState(() {
      _syncedBills = bills;
      _stage = _SyncStage.results;
    });
  }

  Future<void> _addAllBills() async {
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null) return;
    final service = ref.read(firestoreServiceProvider);
    for (final bill in _syncedBills) {
      await service.addBill(user.uid, bill);
    }
    if (!mounted) return;
    setState(() => _stage = _SyncStage.success);
    await Future.delayed(const Duration(milliseconds: 1500));
    if (!mounted) return;
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Positioned.fill(
      child: GestureDetector(
        onTap: widget.onClose,
        child: Container(
          color: Colors.black54,
          child: Center(
            child: GestureDetector(
              onTap: () {},
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: _stage == _SyncStage.scanning
                    ? _buildScanningView(isDark)
                    : _stage == _SyncStage.results
                    ? _buildResultsView(isDark)
                    : _buildSuccessView(isDark),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScanningView(bool isDark) {
    return Container(
      key: const ValueKey('scanning'),
      width: 480,
      padding: const EdgeInsets.all(48),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _pulseAnimation,
            builder: (context, child) {
              return Opacity(opacity: _pulseAnimation.value, child: child);
            },
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.primaryContainerLight.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                AppIcons.refresh,
                size: 36,
                color: AppColors.primaryContainerLight,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Hesaplar Taranıyor...',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: isDark
                  ? AppColors.onSurfaceDark
                  : AppColors.onSurfaceLight,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Ziraat Bankası, Garanti BBVA ve İş Bankası\nhesaplarınız taranıyor...',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: isDark
                  ? AppColors.onSurfaceVariantDark
                  : AppColors.onSurfaceVariantLight,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: 200,
            child: LinearProgressIndicator(
              backgroundColor: isDark
                  ? AppColors.cardBorderDark
                  : AppColors.cardBorderLight,
              valueColor: const AlwaysStoppedAnimation(
                AppColors.primaryContainerLight,
              ),
              minHeight: 4,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Bu işlem birkaç saniye sürebilir',
            style: TextStyle(
              fontSize: 12,
              fontStyle: FontStyle.italic,
              color: isDark
                  ? AppColors.onSurfaceVariantDark
                  : AppColors.onSurfaceVariantLight,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsView(bool isDark) {
    final totalAmount = _syncedBills.fold<double>(
      0,
      (sum, b) => sum + b.amount,
    );
    final fmt = NumberFormat.currency(locale: 'tr', symbol: '₺');

    return Container(
      key: const ValueKey('results'),
      width: 560,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.8,
      ),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_syncedBills.length} Fatura Bulundu',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? AppColors.onSurfaceDark
                            : AppColors.onSurfaceLight,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Aşağıdaki faturaları kontrol paneline ekleyebilirsiniz',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? AppColors.onSurfaceVariantDark
                            : AppColors.onSurfaceVariantLight,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(AppIcons.x, size: 20),
                  onPressed: widget.onClose,
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              itemCount: _syncedBills.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) =>
                  _SyncBillCard(bill: _syncedBills[index], isDark: isDark),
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
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: widget.onClose,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'İptal',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _addAllBills,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryContainerLight,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'Tümünü Ekle (${fmt.format(totalAmount)})',
                      style: const TextStyle(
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
    );
  }

  Widget _buildSuccessView(bool isDark) {
    return Container(
      key: const ValueKey('success'),
      width: 480,
      padding: const EdgeInsets.all(48),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              AppIcons.check,
              size: 36,
              color: AppColors.success,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            '${_syncedBills.length} Fatura Eklendi',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: isDark
                  ? AppColors.onSurfaceDark
                  : AppColors.onSurfaceLight,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Faturalarınız kontrol paneline başarıyla aktarıldı.\nKontrol panelinizde görüntüleyebilirsiniz.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: isDark
                  ? AppColors.onSurfaceVariantDark
                  : AppColors.onSurfaceVariantLight,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncBillCard extends StatefulWidget {
  final BillModel bill;
  final bool isDark;
  const _SyncBillCard({required this.bill, required this.isDark});
  @override
  State<_SyncBillCard> createState() => _SyncBillCardState();
}

class _SyncBillCardState extends State<_SyncBillCard> {
  bool _isHovered = false;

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

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'Elektrik':
        return AppColors.billAmber;
      case 'İnternet':
        return AppColors.info;
      case 'Kira':
        return AppColors.primaryContainerLight;
      case 'Su':
        return AppColors.info;
      case 'Doğalgaz':
        return AppColors.billAmber;
      case 'Sigorta':
        return AppColors.danger;
      case 'Telefon':
        return AppColors.success;
      case 'Eğlence':
        return AppColors.danger;
      default:
        return AppColors.primaryContainerLight;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bill = widget.bill;
    final isDark = widget.isDark;
    final categoryColor = _getCategoryColor(bill.category);
    final fmt = NumberFormat.currency(locale: 'tr', symbol: '₺');

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.ease,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _isHovered
              ? AppColors.primaryContainerLight.withValues(alpha: 0.04)
              : (isDark ? AppColors.surfaceDark : const Color(0xFFF6F7F9)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _isHovered
                ? AppColors.primaryContainerLight.withValues(alpha: 0.2)
                : (isDark
                      ? AppColors.cardBorderDark
                      : AppColors.cardBorderLight),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: categoryColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _getCategoryIcon(bill.category),
                size: 20,
                color: categoryColor,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bill.billerName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${bill.category} · ${DateFormat('d MMM yyyy', 'tr').format(bill.dueDate)}',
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
            Text(
              fmt.format(bill.amount),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryContainerLight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
