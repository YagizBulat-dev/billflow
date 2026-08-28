import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/shared_widgets.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/models/bill_model.dart';
import '../../../shared/models/budget_model.dart';
import '../../../shared/models/payment_model.dart';
import '../../../shared/models/scheduled_payment_model.dart';
import '../widgets/schedule_payment_form.dart';

class PaymentsScreen extends ConsumerStatefulWidget {
  const PaymentsScreen({super.key});

  @override
  ConsumerState<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends ConsumerState<PaymentsScreen> {
  bool showCalendar = true;
  DateTime currentMonth = DateTime.now();
  final Set<String> _processingIds = <String>{};

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final billsAsync = ref.watch(billsProvider);
    final budgetsAsync = ref.watch(budgetsProvider);
    final paymentsAsync = ref.watch(paymentsProvider);
    final scheduledAsync = ref.watch(scheduledPaymentsProvider);

    return billsAsync.when(
      data: (bills) => budgetsAsync.when(
        data: (budgets) => paymentsAsync.when(
          data: (payments) => scheduledAsync.when(
            data: (scheduled) =>
                _buildContent(bills, budgets, payments, scheduled, isDark),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Hata: $e')),
          ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Hata: $e')),
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Hata: $e')),
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Hata: $e')),
    );
  }

  Widget _buildContent(
    List<BillModel> bills,
    List<BudgetModel> budgets,
    List<PaymentModel> payments,
    List<ScheduledPaymentModel> scheduled,
    bool isDark,
  ) {
    final now = DateTime.now();
    final weekBills = bills.where((b) {
      final diff = b.dueDate.difference(now).inDays;
      return diff >= -1 && diff <= 7 && b.status != 'paid';
    }).toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    final weeklyTotal = weekBills.fold<double>(0, (sum, b) => sum + b.amount);
    final totalBudget = budgets.fold<double>(
      0,
      (sum, b) => sum + b.monthlyLimit,
    );

    final autoPayBills = bills
        .where((b) => b.autopay && b.status != 'paid')
        .toList();
    final eligibleBills = bills.where((b) => b.status != 'paid').toList();
    final events = _buildEvents(bills, payments, scheduled);

    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.all(32),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(4),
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
                              _toggleButton('Liste', false),
                              _toggleButton('Takvim', true),
                            ],
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => _openSchedulePayment(bills),
                          icon: const Icon(AppIcons.plus, size: 18),
                          label: const Text('Ödeme Planla'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryContainerLight,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Expanded(
                      child: showCalendar
                          ? _buildCalendar(events, isDark)
                          : _buildList(events, isDark),
                    ),
                    const SizedBox(height: 16),
                    _buildAutoPayments(autoPayBills, eligibleBills, isDark),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              SizedBox(
                width: 320,
                child: _buildThisWeekPanel(
                  weekBills,
                  weeklyTotal,
                  totalBudget,
                  isDark,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _toggleButton(String label, bool isCalendar) {
    return _ToggleButtonWidget(
      label: label,
      isCalendar: isCalendar,
      showCalendar: showCalendar,
      onTap: () => setState(() => showCalendar = isCalendar),
    );
  }

  List<PaymentEvent> _buildEvents(
    List<BillModel> bills,
    List<PaymentModel> payments,
    List<ScheduledPaymentModel> scheduled,
  ) {
    final activeScheduledBillIds = scheduled
        .where((item) => item.status == 'scheduled' && item.billId != null)
        .map((item) => item.billId)
        .toSet();
    final events = <PaymentEvent>[];
    final paymentBillIds = <String>{};

    for (final payment in payments) {
      paymentBillIds.add(payment.billId);
      BillModel? bill;
      for (final item in bills) {
        if (item.id == payment.billId) {
          bill = item;
          break;
        }
      }
      events.add(
        PaymentEvent(
          id: 'payment-${payment.id}',
          date: payment.paidDate,
          title: bill?.billerName ?? 'Ödeme',
          amount: payment.amountPaid,
          kind: 'completed',
          bill: bill,
        ),
      );
    }

    for (final bill in bills) {
      if (bill.status == 'paid') {
        if (!paymentBillIds.contains(bill.id)) {
          events.add(
            PaymentEvent(
              id: 'paid-${bill.id}',
              date: bill.dueDate,
              title: bill.billerName,
              amount: bill.amount,
              kind: 'completed',
              bill: bill,
            ),
          );
        }
      } else if (!activeScheduledBillIds.contains(bill.id)) {
        events.add(
          PaymentEvent(
            id: 'bill-${bill.id}',
            date: bill.dueDate,
            title: bill.billerName,
            amount: bill.amount,
            kind: bill.status == 'overdue' ? 'overdue' : 'due',
            bill: bill,
          ),
        );
      }
    }

    for (final item in scheduled.where((item) => item.status == 'scheduled')) {
      events.add(
        PaymentEvent(
          id: 'scheduled-${item.id}',
          date: item.scheduledDate,
          title: item.billerName,
          amount: item.amount,
          kind: 'scheduled',
          scheduled: item,
        ),
      );
    }

    return events..sort((a, b) => a.date.compareTo(b.date));
  }

  Widget _buildList(List<PaymentEvent> events, bool isDark) {
    final visible = events
        .where(
          (event) =>
              event.date.month == currentMonth.month &&
              event.date.year == currentMonth.year,
        )
        .toList();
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
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    DateFormat('MMMM yyyy', 'tr').format(currentMonth),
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
                  tooltip: 'Önceki ay',
                  icon: const Icon(AppIcons.chevronLeft, size: 20),
                  onPressed: () => setState(
                    () => currentMonth = DateTime(
                      currentMonth.year,
                      currentMonth.month - 1,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Sonraki ay',
                  icon: const Icon(AppIcons.chevronRight, size: 20),
                  onPressed: () => setState(
                    () => currentMonth = DateTime(
                      currentMonth.year,
                      currentMonth.month + 1,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Text(
                      'Bu ay ödeme bulunamadı',
                      style: TextStyle(
                        color: isDark
                            ? AppColors.onSurfaceVariantDark
                            : AppColors.onSurfaceVariantLight,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) =>
                        _eventListTile(visible[index], isDark),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _eventListTile(PaymentEvent event, bool isDark) {
    final date = DateFormat('d MMM yyyy, HH:mm', 'tr').format(event.date);
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      tileColor: isDark ? AppColors.surfaceDark : const Color(0xFFF6F7F9),
      leading: Icon(event.icon, color: event.color),
      title: Text(event.title, overflow: TextOverflow.ellipsis),
      subtitle: Text('$date · ${event.statusLabel}'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            NumberFormat.currency(
              locale: 'tr',
              symbol: '₺',
            ).format(event.amount),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (event.bill != null && event.kind != 'completed')
            IconButton(
              tooltip: 'Öde',
              icon: const Icon(Icons.check_circle_outline),
              color: AppColors.primaryContainerLight,
              onPressed: () => _payBill(event.bill!),
            ),
          if (event.scheduled != null)
            PopupMenuButton<String>(
              tooltip: 'Ödeme işlemleri',
              onSelected: (value) {
                if (value == 'pay') {
                  _completeScheduled(event.scheduled!);
                } else if (value == 'cancel') {
                  _cancelScheduled(event.scheduled!);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'pay', child: Text('Şimdi tamamla')),
                PopupMenuItem(value: 'cancel', child: Text('Planı iptal et')),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildCalendar(List<PaymentEvent> events, bool isDark) {
    final now = DateTime.now();
    final year = currentMonth.year;
    final month = currentMonth.month;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final firstWeekday = DateTime(year, month, 1).weekday - 1;

    final eventsThisMonth = events.where(
      (event) => event.date.month == month && event.date.year == year,
    );
    final eventsByDay = <int, List<PaymentEvent>>{};
    for (final event in eventsThisMonth) {
      eventsByDay.putIfAbsent(event.date.day, () => []).add(event);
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
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      DateFormat('MMMM yyyy', 'tr').format(currentMonth),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? AppColors.onSurfaceDark
                            : AppColors.onSurfaceLight,
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton(
                      icon: const Icon(AppIcons.chevronLeft, size: 20),
                      onPressed: () => setState(
                        () => currentMonth = DateTime(year, month - 1),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(AppIcons.chevronRight, size: 20),
                      onPressed: () => setState(
                        () => currentMonth = DateTime(year, month + 1),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    _legendDot(AppColors.primaryContainerLight, 'Planlandı'),
                    const SizedBox(width: 16),
                    _legendDot(AppColors.billAmber, 'Yaklaşıyor'),
                    const SizedBox(width: 16),
                    _legendDot(AppColors.danger, 'Gecikmiş'),
                  ],
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : const Color(0xFFF1F3FF),
              border: Border(
                top: BorderSide(
                  color: isDark
                      ? AppColors.cardBorderDark
                      : AppColors.cardBorderLight,
                ),
                bottom: BorderSide(
                  color: isDark
                      ? AppColors.cardBorderDark
                      : AppColors.cardBorderLight,
                ),
              ),
            ),
            child: Row(
              children: ['PZT', 'SALI', 'ÇAR', 'PER', 'CUM', 'CMT', 'PAZ']
                  .map(
                    (d) => Expanded(
                      child: Center(
                        child: Text(
                          d,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? AppColors.onSurfaceVariantDark
                                : AppColors.onSurfaceVariantLight,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: EdgeInsets.zero,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                childAspectRatio: 1.2,
              ),
              itemCount: firstWeekday + daysInMonth,
              itemBuilder: (context, index) {
                final day = index - firstWeekday + 1;
                final isCurrentMonth = day >= 1 && day <= daysInMonth;
                final isToday =
                    isCurrentMonth &&
                    day == now.day &&
                    month == now.month &&
                    year == now.year;
                final dayEvents = isCurrentMonth
                    ? (eventsByDay[day] ?? [])
                    : <PaymentEvent>[];

                return Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: isToday
                        ? AppColors.primaryContainerLight.withValues(
                            alpha: 0.05,
                          )
                        : null,
                    border: Border.all(
                      color: isDark
                          ? AppColors.cardBorderDark
                          : AppColors.cardBorderLight,
                      width: 0.5,
                    ),
                  ),
                  child: InkWell(
                    onTap: dayEvents.isEmpty
                        ? null
                        : () => _showDayEvents(day, dayEvents, isDark),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (isToday)
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: AppColors.primaryContainerLight,
                                width: 2,
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Center(
                              child: Text(
                                '$day',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryContainerLight,
                                ),
                              ),
                            ),
                          )
                        else
                          Text(
                            isCurrentMonth ? '$day' : '',
                            style: TextStyle(
                              fontSize: 12,
                              color: isCurrentMonth
                                  ? (isDark
                                        ? AppColors.onSurfaceDark
                                        : AppColors.onSurfaceLight)
                                  : Colors.transparent,
                            ),
                          ),
                        for (final event in dayEvents.take(2))
                          _calendarEvent(
                            '${event.title} - ${NumberFormat.currency(locale: 'tr', symbol: '₺').format(event.amount)}',
                            event.color,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _calendarEvent(String text, Color color) {
    return Container(
      margin: const EdgeInsets.only(top: 2),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border(left: BorderSide(color: color, width: 2)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 8,
          fontWeight: FontWeight.w700,
          color: color,
        ),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Future<void> _showDayEvents(
    int day,
    List<PaymentEvent> events,
    bool isDark,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$day ${DateFormat('MMMM yyyy', 'tr').format(currentMonth)}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              ...events.map((event) => _eventListTile(event, isDark)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openSchedulePayment(List<BillModel> bills) async {
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Oturum bulunamadı')));
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => SchedulePaymentForm(
        userId: user.uid,
        bills: bills,
        onClose: () => Navigator.of(context).pop(),
      ),
    );
  }

  Future<void> _payBill(BillModel bill) async {
    if (_processingIds.contains(bill.id)) return;
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null) return;

    setState(() => _processingIds.add(bill.id));
    try {
      await ref.read(firestoreServiceProvider).markBillPaid(user.uid, bill);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${bill.billerName} ödendi'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ödeme kaydedilemedi: $error'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _processingIds.remove(bill.id));
    }
  }

  Future<void> _completeScheduled(ScheduledPaymentModel payment) async {
    if (_processingIds.contains(payment.id)) return;
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null) return;
    setState(() => _processingIds.add(payment.id));
    try {
      await ref
          .read(firestoreServiceProvider)
          .completeScheduledPayment(user.uid, payment);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Planlı ödeme tamamlandı'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Planlı ödeme tamamlanamadı: $error'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _processingIds.remove(payment.id));
    }
  }

  Future<void> _cancelScheduled(ScheduledPaymentModel payment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ödemeyi iptal et'),
        content: Text(
          '${payment.billerName} için planlı ödeme iptal edilsin mi?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('İptal et'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null) return;
    try {
      await ref
          .read(firestoreServiceProvider)
          .cancelScheduledPayment(user.uid, payment.id);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Plan iptal edilemedi: $error')));
      }
    }
  }

  Future<void> _updateAutopay(BillModel bill, bool value) async {
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null) return;
    try {
      await ref
          .read(firestoreServiceProvider)
          .updateBill(user.uid, bill.copyWith(autopay: value));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Otomatik ödeme güncellenemedi: $error')),
        );
      }
    }
  }

  Future<void> _showAutopayManager(List<BillModel> bills) async {
    await showDialog<void>(
      context: context,
      builder: (context) =>
          _AutopayManagerDialog(bills: bills, onToggle: _updateAutopay),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).brightness == Brightness.dark
                ? AppColors.onSurfaceVariantDark
                : AppColors.onSurfaceVariantLight,
          ),
        ),
      ],
    );
  }

  Widget _buildAutoPayments(
    List<BillModel> autoPayBills,
    List<BillModel> eligibleBills,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    AppIcons.repeat,
                    size: 20,
                    color: AppColors.primaryContainerLight,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Otomatik Ödemeler',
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
              TextButton.icon(
                onPressed: () => _showAutopayManager(eligibleBills),
                icon: const Icon(Icons.settings_outlined, size: 14),
                label: const Text('Tümünü Yönet'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primaryContainerLight,
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 80,
            child: autoPayBills.isEmpty
                ? Center(
                    child: Text(
                      'Otomatik ödeme bulunamadı',
                      style: TextStyle(
                        color: isDark
                            ? AppColors.onSurfaceVariantDark
                            : AppColors.onSurfaceVariantLight,
                      ),
                    ),
                  )
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: autoPayBills.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 16),
                    itemBuilder: (context, index) {
                      final bill = autoPayBills[index];
                      return _AutoPayItemWidget(bill: bill, isDark: isDark);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildThisWeekPanel(
    List<BillModel> weekBills,
    double weeklyTotal,
    double totalBudget,
    bool isDark,
  ) {
    final now = DateTime.now();
    final budgetPercent = totalBudget > 0
        ? (weeklyTotal / totalBudget).clamp(0.0, 1.0)
        : 0.0;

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
          Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Bu Hafta',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? AppColors.onSurfaceDark
                        : AppColors.onSurfaceLight,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (isDark
                                ? AppColors.primaryContainerDark
                                : AppColors.primaryContainerLight)
                            .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${weekBills.length} Ödeme',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? AppColors.primaryContainerDark
                          : AppColors.primaryContainerLight,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: weekBills.isEmpty
                ? Center(
                    child: Text(
                      'Bu hafta ödeme yok',
                      style: TextStyle(
                        color: isDark
                            ? AppColors.onSurfaceVariantDark
                            : AppColors.onSurfaceVariantLight,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    itemCount: weekBills.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) => _weekPaymentCard(
                      weekBills[index],
                      now,
                      isDark,
                      onPay: () => _payBill(weekBills[index]),
                      isProcessing: _processingIds.contains(
                        weekBills[index].id,
                      ),
                    ),
                  ),
          ),
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.sidebarBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Toplam Haftalık Ödeme',
                    style: TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    NumberFormat.currency(
                      locale: 'tr',
                      symbol: '₺',
                    ).format(weeklyTotal),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: budgetPercent,
                    backgroundColor: Colors.white10,
                    valueColor: const AlwaysStoppedAnimation(
                      AppColors.primaryContainerLight,
                    ),
                    minHeight: 6,
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'Aylık Bütçenin %${(budgetPercent * 100).toStringAsFixed(0)}\'i',
                    style: const TextStyle(fontSize: 10, color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _weekPaymentCard(
    BillModel bill,
    DateTime now,
    bool isDark, {
    required VoidCallback onPay,
    required bool isProcessing,
  }) {
    return _WeekPaymentCardWidget(
      bill: bill,
      now: now,
      isDark: isDark,
      onPay: onPay,
      isProcessing: isProcessing,
    );
  }
}

class _AutopayManagerDialog extends StatefulWidget {
  final List<BillModel> bills;
  final Future<void> Function(BillModel bill, bool value) onToggle;

  const _AutopayManagerDialog({required this.bills, required this.onToggle});

  @override
  State<_AutopayManagerDialog> createState() => _AutopayManagerDialogState();
}

class _AutopayManagerDialogState extends State<_AutopayManagerDialog> {
  late final List<BillModel> _bills = List.of(widget.bills);

  Future<void> _toggle(BillModel bill, bool value) async {
    // Reflect the change immediately on the open dialog, before (or even if)
    // the Firestore snapshot round-trip never rebuilds this route.
    setState(() {
      final index = _bills.indexWhere((b) => b.id == bill.id);
      if (index >= 0) {
        _bills[index] = bill.copyWith(autopay: value);
      }
    });
    await widget.onToggle(bill, value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Otomatik ödemeleri yönet'),
      content: SizedBox(
        width: 420,
        child: _bills.isEmpty
            ? const Text('Yönetilecek otomatik ödeme bulunamadı.')
            : ListView(
                shrinkWrap: true,
                children: _bills
                    .map(
                      (bill) => SwitchListTile.adaptive(
                        value: bill.autopay,
                        title: Text(bill.billerName),
                        subtitle: Text(
                          NumberFormat.currency(
                            locale: 'tr',
                            symbol: '₺',
                          ).format(bill.amount),
                        ),
                        onChanged: (value) => _toggle(bill, value),
                      ),
                    )
                    .toList(),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Kapat'),
        ),
      ],
    );
  }
}

class PaymentEvent {
  final String id;
  final DateTime date;
  final String title;
  final double amount;
  final String kind;
  final BillModel? bill;
  final ScheduledPaymentModel? scheduled;

  const PaymentEvent({
    required this.id,
    required this.date,
    required this.title,
    required this.amount,
    required this.kind,
    this.bill,
    this.scheduled,
  });

  Color get color {
    switch (kind) {
      case 'completed':
        return AppColors.success;
      case 'overdue':
        return AppColors.danger;
      case 'scheduled':
        return AppColors.primaryContainerLight;
      default:
        return AppColors.billAmber;
    }
  }

  String get statusLabel {
    switch (kind) {
      case 'completed':
        return 'Tamamlandı';
      case 'overdue':
        return 'Gecikmiş';
      case 'scheduled':
        return 'Planlandı';
      default:
        return 'Bekliyor';
    }
  }

  IconData get icon {
    switch (kind) {
      case 'completed':
        return Icons.check_circle_outline;
      case 'overdue':
        return Icons.warning_amber_outlined;
      case 'scheduled':
        return Icons.event_available_outlined;
      default:
        return Icons.schedule_outlined;
    }
  }
}

IconData getCategoryIcon(String category) {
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

class _WeekPaymentCardWidget extends StatefulWidget {
  final BillModel bill;
  final DateTime now;
  final bool isDark;
  final VoidCallback onPay;
  final bool isProcessing;
  const _WeekPaymentCardWidget({
    required this.bill,
    required this.now,
    required this.isDark,
    required this.onPay,
    required this.isProcessing,
  });
  @override
  State<_WeekPaymentCardWidget> createState() => _WeekPaymentCardWidgetState();
}

class _WeekPaymentCardWidgetState extends State<_WeekPaymentCardWidget> {
  bool _isHovered = false;
  @override
  Widget build(BuildContext context) {
    final daysUntil = widget.bill.dueDate.difference(widget.now).inDays;
    final isToday = daysUntil == 0;
    final isTomorrow = daysUntil == 1;
    final isOverdue = widget.bill.status == 'overdue' || daysUntil < 0;
    final statusColor = isOverdue
        ? AppColors.danger
        : isToday
        ? AppColors.primaryContainerLight
        : isTomorrow
        ? AppColors.billAmber
        : (widget.isDark
              ? AppColors.onSurfaceVariantDark
              : AppColors.onSurfaceVariantLight);
    final bgColor = isOverdue
        ? AppColors.billCoralLight
        : isToday
        ? AppColors.primaryContainerLight.withValues(alpha: 0.05)
        : isTomorrow
        ? AppColors.billAmberLight
        : (widget.isDark ? AppColors.surfaceDark : Colors.white);
    String dateText;
    if (isOverdue) {
      dateText = 'Gecikmiş';
    } else if (isToday) {
      dateText = 'Bugün';
    } else if (isTomorrow) {
      dateText = 'Yarın';
    } else {
      dateText = DateFormat('d MMMM, EEEE', 'tr').format(widget.bill.dueDate);
    }
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.ease,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _isHovered
              ? (widget.isDark
                    ? const Color(0xFF252530)
                    : const Color(0xFFF2F3F8))
              : bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _isHovered
                ? AppColors.primaryContainerLight.withValues(alpha: 0.3)
                : (isToday
                      ? AppColors.primaryContainerLight
                      : (widget.isDark
                            ? AppColors.cardBorderDark
                            : AppColors.cardBorderLight)),
            width: isToday ? 2 : 1,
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: widget.isDark
                              ? AppColors.surfaceDark
                              : Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: widget.isDark
                                ? AppColors.cardBorderDark
                                : AppColors.cardBorderLight,
                          ),
                        ),
                        child: Icon(
                          getCategoryIcon(widget.bill.category),
                          size: 20,
                          color: statusColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.bill.billerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              dateText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: isToday
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isToday
                                    ? AppColors.primaryContainerLight
                                    : (widget.isDark
                                          ? AppColors.onSurfaceVariantDark
                                          : AppColors.onSurfaceVariantLight),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (isOverdue || isTomorrow)
                  StatusBadge(
                    label: isOverdue ? 'Gecikmiş' : '1 Gün Kaldı',
                    color: statusColor,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  NumberFormat.currency(
                    locale: 'tr',
                    symbol: '₺',
                  ).format(widget.bill.amount),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                ElevatedButton(
                  onPressed: widget.isProcessing ? null : widget.onPay,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isToday || isOverdue
                        ? AppColors.primaryContainerLight
                        : Colors.transparent,
                    foregroundColor: isToday || isOverdue
                        ? Colors.white
                        : AppColors.primaryContainerLight,
                    side: isToday || isOverdue
                        ? null
                        : const BorderSide(
                            color: AppColors.primaryContainerLight,
                          ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: widget.isProcessing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Öde',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AutoPayItemWidget extends StatefulWidget {
  final BillModel bill;
  final bool isDark;
  const _AutoPayItemWidget({required this.bill, required this.isDark});
  @override
  State<_AutoPayItemWidget> createState() => _AutoPayItemWidgetState();
}

class _AutoPayItemWidgetState extends State<_AutoPayItemWidget> {
  bool _isHovered = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.ease,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: _isHovered
              ? AppColors.primaryContainerLight.withValues(alpha: 0.05)
              : (widget.isDark
                    ? AppColors.surfaceDark
                    : const Color(0xFFF6F7F9)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _isHovered
                ? AppColors.primaryContainerLight.withValues(alpha: 0.2)
                : (widget.isDark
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
                color: widget.isDark ? AppColors.surfaceDark : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: widget.isDark
                      ? AppColors.cardBorderDark
                      : AppColors.cardBorderLight,
                ),
              ),
              child: Icon(
                getCategoryIcon(widget.bill.category),
                size: 20,
                color: AppColors.primaryContainerLight,
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  widget.bill.billerName,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${NumberFormat.currency(locale: 'tr', symbol: '₺').format(widget.bill.amount)} - Her ayın ${widget.bill.dueDate.day}',
                  style: TextStyle(
                    fontSize: 10,
                    color: widget.isDark
                        ? AppColors.onSurfaceVariantDark
                        : AppColors.onSurfaceVariantLight,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ToggleButtonWidget extends StatefulWidget {
  final String label;
  final bool isCalendar;
  final bool showCalendar;
  final VoidCallback onTap;
  const _ToggleButtonWidget({
    required this.label,
    required this.isCalendar,
    required this.showCalendar,
    required this.onTap,
  });
  @override
  State<_ToggleButtonWidget> createState() => _ToggleButtonWidgetState();
}

class _ToggleButtonWidgetState extends State<_ToggleButtonWidget> {
  bool _isHovered = false;
  @override
  Widget build(BuildContext context) {
    final isSelected = widget.showCalendar == widget.isCalendar;
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.ease,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? (Theme.of(context).brightness == Brightness.dark
                      ? AppColors.surfaceDark
                      : Colors.white)
                : (_isHovered
                      ? (Theme.of(context).brightness == Brightness.dark
                                ? AppColors.surfaceDark
                                : Colors.white)
                            .withValues(alpha: 0.5)
                      : Colors.transparent),
            borderRadius: BorderRadius.circular(8),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 4,
                    ),
                  ]
                : (_isHovered
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 2,
                          ),
                        ]
                      : null),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isSelected
                  ? AppColors.primaryContainerLight
                  : (Theme.of(context).brightness == Brightness.dark
                        ? AppColors.onSurfaceVariantDark
                        : AppColors.onSurfaceVariantLight),
            ),
          ),
        ),
      ),
    );
  }
}
