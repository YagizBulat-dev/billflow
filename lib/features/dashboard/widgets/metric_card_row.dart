import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../shared/providers/providers.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/shared_widgets.dart';

class MetricCardRow extends ConsumerWidget {
  const MetricCardRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final billsAsync = ref.watch(billsProvider);

    return billsAsync.when(
      data: (bills) {
        final totalAmount = bills.fold(0.0, (s, b) => s + b.amount);
        final paidAmount = bills
            .where((b) => b.status == 'paid')
            .fold(0.0, (s, b) => s + b.amount);
        final pendingAmount = bills
            .where((b) => b.status == 'pending')
            .fold(0.0, (s, b) => s + b.amount);

        return Row(
          children: [
            Expanded(
              child: MetricCard(
                title: 'Toplam Yükümlülük',
                value: '₺${totalAmount.toStringAsFixed(0)}',
                subtitle: '${bills.length} fatura kayıtlı',
                trailing: Icon(AppIcons.wallet, color: AppColors.primaryContainerLight, size: 20),
                onTap: () => context.go('/bills'),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: MetricCard(
                title: 'Bu Ay Ödenen',
                value: '₺${paidAmount.toStringAsFixed(0)}',
                subtitle:
                    '${bills.where((b) => b.status == 'paid').length} fatura ödendi',
                trailing: Icon(AppIcons.checkCircle, color: AppColors.success, size: 20),
                onTap: () => context.go('/payments'),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: MetricCard(
                title: 'Yaklaşan Ödemeler',
                value: '₺${pendingAmount.toStringAsFixed(0)}',
                subtitle:
                    '${bills.where((b) => b.status == 'pending').length} fatura bekliyor',
                trailing: Icon(AppIcons.clock, color: AppColors.billAmber, size: 20),
                onTap: () => context.go('/payments'),
              ),
            ),
          ],
        );
      },
      loading: () => Row(
        children: [
          MetricCard.loadingIndicator(),
          const SizedBox(width: 20),
          MetricCard.loadingIndicator(),
          const SizedBox(width: 20),
          MetricCard.loadingIndicator(),
        ],
      ),
      error: (e, _) => Row(
        children: [
          MetricCard.errorIndicator(),
          const SizedBox(width: 20),
        ],
      ),
    );
  }
}