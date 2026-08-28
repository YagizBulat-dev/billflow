import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../shared/models/bill_model.dart';
import '../../../shared/models/scheduled_payment_model.dart';
import '../../../shared/providers/providers.dart';

class SchedulePaymentForm extends ConsumerStatefulWidget {
  final String userId;
  final List<BillModel> bills;
  final VoidCallback onClose;

  const SchedulePaymentForm({
    super.key,
    required this.userId,
    required this.bills,
    required this.onClose,
  });

  @override
  ConsumerState<SchedulePaymentForm> createState() =>
      _SchedulePaymentFormState();
}

class _SchedulePaymentFormState extends ConsumerState<SchedulePaymentForm> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();
  final _notesController = TextEditingController();
  String? _billId;
  String _method = 'bank_transfer';
  DateTime _scheduledDate = DateTime.now().add(const Duration(days: 1));
  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  BillModel? get _selectedBill {
    final id = _billId;
    if (id == null) return null;
    for (final bill in widget.bills) {
      if (bill.id == id) return bill;
    }
    return null;
  }

  void _selectBill(String? value) {
    final bill = value == null
        ? null
        : widget.bills.firstWhere((item) => item.id == value);
    setState(() {
      _billId = value;
      if (bill != null) {
        _nameController.text = bill.billerName;
        _amountController.text = bill.amount.toStringAsFixed(2);
      }
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _scheduledDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (picked != null && mounted) {
      setState(() => _scheduledDate = picked);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = double.tryParse(
      _amountController.text.trim().replaceAll(',', '.'),
    );
    if (amount == null || amount <= 0) return;

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _isSaving = true);
    final now = DateTime.now();
    final bill = _selectedBill;
    final scheduled = ScheduledPaymentModel(
      id: '',
      userId: widget.userId,
      billId: bill?.id,
      billerName: bill?.billerName ?? _nameController.text.trim(),
      category: bill?.category ?? 'Diğer',
      amount: bill?.amount ?? amount,
      scheduledDate: _scheduledDate,
      method: _method,
      source: 'manual',
      notes: _notesController.text.trim(),
      createdAt: now,
      updatedAt: now,
    );

    try {
      await ref
          .read(firestoreServiceProvider)
          .addScheduledPayment(widget.userId, scheduled);
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ödeme planlandı'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
      widget.onClose();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ödeme planlanamadı: $error'),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 480,
      margin: const EdgeInsets.all(32),
      constraints: BoxConstraints(
        maxWidth: 480,
        maxHeight: MediaQuery.sizeOf(context).height - 64,
      ),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Ödeme Planla',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? AppColors.onSurfaceDark
                            : AppColors.onSurfaceLight,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Kapat',
                    onPressed: _isSaving ? null : widget.onClose,
                    icon: const Icon(AppIcons.x, size: 20),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String?>(
                      initialValue: _billId,
                      decoration: const InputDecoration(
                        labelText: 'Faturaya bağla (opsiyonel)',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Manuel ödeme emri'),
                        ),
                        ...widget.bills
                            .where((bill) => bill.status != 'paid')
                            .map(
                              (bill) => DropdownMenuItem<String?>(
                                value: bill.id,
                                child: Text(bill.billerName),
                              ),
                            ),
                      ],
                      onChanged: _isSaving ? null : _selectBill,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _nameController,
                      enabled: _selectedBill == null && !_isSaving,
                      decoration: const InputDecoration(
                        labelText: 'Alacaklı / kurum',
                      ),
                      validator: (value) {
                        if (_selectedBill == null &&
                            (value == null || value.trim().isEmpty)) {
                          return 'Kurum adı gerekli';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _amountController,
                      enabled: _selectedBill == null && !_isSaving,
                      decoration: const InputDecoration(
                        labelText: 'Tutar (₺)',
                        prefixText: '₺ ',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (value) {
                        final parsed = double.tryParse(
                          (value ?? '').trim().replaceAll(',', '.'),
                        );
                        if (parsed == null || parsed <= 0) {
                          return 'Geçerli bir tutar girin';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    InkWell(
                      onTap: _isSaving ? null : _pickDate,
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Ödeme tarihi',
                          suffixIcon: Icon(AppIcons.calendar, size: 20),
                        ),
                        child: Text(
                          DateFormat(
                            'd MMMM yyyy',
                            'tr',
                          ).format(_scheduledDate),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    RadioGroup<String>(
                      groupValue: _method,
                      onChanged: (value) {
                        if (!_isSaving) {
                          setState(() => _method = value ?? _method);
                        }
                      },
                      child: Row(
                        children: [
                          Expanded(
                            child: RadioListTile<String>(
                              dense: true,
                              title: const Text(
                                'Banka',
                                style: TextStyle(fontSize: 13),
                              ),
                              value: 'bank_transfer',
                            ),
                          ),
                          Expanded(
                            child: RadioListTile<String>(
                              dense: true,
                              title: const Text(
                                'Kart',
                                style: TextStyle(fontSize: 13),
                              ),
                              value: 'credit_card',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _notesController,
                      maxLength: 500,
                      maxLines: 2,
                      enabled: !_isSaving,
                      decoration: const InputDecoration(labelText: 'Not'),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _isSaving ? null : widget.onClose,
                            child: const Text('İptal'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _isSaving ? null : _save,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryContainerLight,
                              foregroundColor: Colors.white,
                            ),
                            child: _isSaving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Planla'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
