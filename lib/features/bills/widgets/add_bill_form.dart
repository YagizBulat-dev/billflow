import 'package:flutter/material.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';

class AddBillForm extends StatelessWidget {
  final VoidCallback onClose;

  const AddBillForm({super.key, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: 480,
      margin: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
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
                  'Yeni Fatura Ekle',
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
                  onPressed: onClose,
                ),
              ],
            ),
          ),
          // Form
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const TextField(
                  decoration: InputDecoration(labelText: 'Fatura Kurumu'),
                ),
                const SizedBox(height: 16),
                const TextField(
                  decoration: InputDecoration(labelText: 'Kategori'),
                ),
                const SizedBox(height: 16),
                const TextField(
                  decoration: InputDecoration(labelText: 'Tutar (₺)'),
                ),
                const SizedBox(height: 16),
                const TextField(
                  decoration: InputDecoration(labelText: 'Vade Tarihi'),
                ),
                const SizedBox(height: 16),
                RadioGroup<String>(
                  groupValue: 'one-time',
                  onChanged: (v) {},
                  child: Row(
                    children: [
                      Expanded(
                        child: RadioListTile<String>(
                          title: const Text(
                            'Tek Seferlik',
                            style: TextStyle(fontSize: 13),
                          ),
                          value: 'one-time',
                          activeColor: AppColors.primaryContainerLight,
                        ),
                      ),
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
                const SizedBox(height: 16),
                SwitchListTile(
                  title: const Text(
                    'Otomatik Ödeme',
                    style: TextStyle(fontSize: 14),
                  ),
                  value: false,
                  onChanged: (v) {},
                  activeThumbColor: AppColors.primaryContainerLight,
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onClose,
                        child: const Text('İptal'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: onClose,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryContainerLight,
                        ),
                        child: const Text(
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
        ],
      ),
    );
  }
}
