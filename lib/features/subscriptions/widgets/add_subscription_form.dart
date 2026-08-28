import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../shared/models/subscription_model.dart';
import '../../../shared/providers/providers.dart';

/// Functional "Add Subscription" form modeled on the bill form: it collects
/// every model-required field (serviceName, category, amount, billingCycle,
/// nextBillingDate) plus defaulted optional state (isActive, priceHistory,
/// billId), validates input, persists through [firestoreServiceProvider], and
/// only closes the overlay on success.
class AddSubscriptionForm extends ConsumerStatefulWidget {
  final String userId;
  final VoidCallback onClose;

  const AddSubscriptionForm({
    super.key,
    required this.userId,
    required this.onClose,
  });

  @override
  ConsumerState<AddSubscriptionForm> createState() =>
      _AddSubscriptionFormState();
}

class _AddSubscriptionFormState extends ConsumerState<AddSubscriptionForm> {
  static const _categories = [
    'Eğlence',
    'Yazılım',
    'Eğitim',
    'Sağlık',
    'Fitness',
    'Diğer',
  ];

  final _formKey = GlobalKey<FormState>();
  final _serviceNameController = TextEditingController();
  final _amountController = TextEditingController();
  String _category = _categories.first;
  String _billingCycle = 'monthly';
  DateTime _nextBillingDate = DateTime(
    DateTime.now().year,
    DateTime.now().month + 1,
    1,
  );
  bool _isSaving = false;

  @override
  void dispose() {
    _serviceNameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  String? _validateServiceName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Hizmet adı gerekli';
    }
    return null;
  }

  String? _validateAmount(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Tutar gerekli';
    }
    final amount = double.tryParse(value.trim().replaceAll(',', '.'));
    if (amount == null || amount <= 0) {
      return 'Geçerli bir tutar girin';
    }
    return null;
  }

  Future<void> _pickNextBillingDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextBillingDate.isAfter(now)
          ? _nextBillingDate
          : now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365 * 2)),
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
      setState(() => _nextBillingDate = picked);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _isSaving = true);
    try {
      final sub = SubscriptionModel(
        id: '',
        userId: widget.userId,
        billId: '',
        serviceName: _serviceNameController.text.trim(),
        category: _category,
        amount: double.parse(
          _amountController.text.trim().replaceAll(',', '.'),
        ),
        billingCycle: _billingCycle,
        isActive: true,
        nextBillingDate: _nextBillingDate,
        priceHistory: const [],
        createdAt: DateTime.now(),
      );
      await ref
          .read(firestoreServiceProvider)
          .addSubscription(widget.userId, sub);
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${sub.serviceName} aboneliği eklendi'),
          backgroundColor: AppColors.success,
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
      widget.onClose();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Abonelik eklenemedi: $e'),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
            // Header
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Yeni Abonelik Ekle',
                    style: TextStyle(
                      fontSize: 20,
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
            // Form
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _serviceNameController,
                      decoration: const InputDecoration(
                        labelText: 'Hizmet Adı',
                      ),
                      validator: _validateServiceName,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _category,
                      decoration: const InputDecoration(labelText: 'Kategori'),
                      items: [
                        for (final category in _categories)
                          DropdownMenuItem(
                            value: category,
                            child: Text(category),
                          ),
                      ],
                      onChanged: (v) =>
                          setState(() => _category = v ?? _category),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _amountController,
                      decoration: const InputDecoration(
                        labelText: 'Tutar (₺)',
                        prefixText: '₺ ',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: _validateAmount,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 16),
                    InkWell(
                      onTap: _pickNextBillingDate,
                      borderRadius: BorderRadius.circular(12),
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Sonraki Ödeme Tarihi',
                          suffixIcon: Icon(AppIcons.calendar, size: 20),
                        ),
                        child: Text(
                          DateFormat(
                            'd MMMM yyyy',
                            'tr',
                          ).format(_nextBillingDate),
                          style: TextStyle(
                            fontSize: 14,
                            color: isDark
                                ? AppColors.onSurfaceDark
                                : AppColors.onSurfaceLight,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    RadioGroup<String>(
                      groupValue: _billingCycle,
                      onChanged: (v) =>
                          setState(() => _billingCycle = v ?? _billingCycle),
                      // RadioListTile/Radio assert on a Material ancestor;
                      // the form's BoxDecoration is only a DecoratedBox, so
                      // provide an explicit transparent Material for the row.
                      child: Material(
                        color: Colors.transparent,
                        child: Row(
                          children: [
                            Expanded(
                              child: RadioListTile<String>(
                                title: const Text(
                                  'Aylık',
                                  style: TextStyle(fontSize: 13),
                                ),
                                value: 'monthly',
                                activeColor: AppColors.primaryContainerLight,
                              ),
                            ),
                            Expanded(
                              child: RadioListTile<String>(
                                title: const Text(
                                  'Yıllık',
                                  style: TextStyle(fontSize: 13),
                                ),
                                value: 'yearly',
                                activeColor: AppColors.primaryContainerLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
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
                                : const Text(
                                    'Kaydet',
                                    style: TextStyle(color: Colors.white),
                                  ),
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
