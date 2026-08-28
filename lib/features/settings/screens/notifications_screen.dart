import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/providers/providers.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final Map<String, bool> _values = {
    'dueDateReminders': true,
    'paymentReminders': true,
    'subscriptionRenewals': true,
    'budgetAlerts': true,
    'reportDigest': false,
  };

  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    final uid = ref.read(currentUidProvider);
    if (uid != null && !_loaded) {
      _loaded = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final fresh = <String, bool>{};
        for (final entry in _preferenceKeys.entries) {
          fresh[entry.key] = await ref
              .read(notificationPreferencesProvider)
              .getPreference(uid, entry.key,
                  fallback: _values[entry.key] ?? false);
        }
        if (mounted) setState(() => _values.addAll(fresh));
      });
    }
  }

  static const _preferenceKeys = {
    'dueDateReminders': 'due_date_reminders',
    'paymentReminders': 'payment_reminders',
    'subscriptionRenewals': 'subscription_renewals',
    'budgetAlerts': 'budget_alerts',
    'reportDigest': 'report_digest',
  };

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final uid = ref.watch(currentUidProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bildirimler',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w600,
              color: isDark
                  ? AppColors.onSurfaceDark
                  : AppColors.onSurfaceLight,
            ),
          ),
          const SizedBox(height: 32),
          _buildPreferences(uid!),
          const SizedBox(height: 32),
          _buildRecentNotifications(isDark),
        ],
      ),
    );
  }

  Future<void> _set(String key, bool value) async {
    final uId = ref.read(currentUidProvider);
    if (uId == null) return;
    setState(() => _values[key] = value);
    await ref
        .read(notificationPreferencesProvider)
        .setPreference(uId, key, value);
  }

  ListTile _buildPreference(String key, bool initialValue, String label) {
    final value = _values[key] ?? initialValue;
    return ListTile(
      title: Text(
        label,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      trailing: Switch(
        value: value,
        onChanged: (bool newValue) {
          setState(() => _values[key] = newValue);
          _set(key, newValue);
        },
        activeThumbColor: AppColors.primaryContainerLight,
      ),
    );
  }

  Widget _buildPreferences(String uid) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildPreference('dueDateReminders', true, 'Tarihseling hatırlatıcısı'),
        _buildPreference('paymentReminders', true, 'Ödeme hatıracı'),
        _buildPreference('subscriptionRenewals', true, 'Abonement yenileme hatırlatıcısı'),
        _buildPreference('budgetAlerts', true, 'Bütçe uyarısı'),
        _buildPreference('reportDigest', false, 'Rapor digesti'),
      ],
    );
  }

  Widget _buildRecentNotifications(bool isDark) {
    // Implementation would go here
    return const Text('Yeni bildirim yok');
  }
}