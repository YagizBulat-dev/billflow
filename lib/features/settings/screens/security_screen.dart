import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/providers/providers.dart';

class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends ConsumerState<SecurityScreen> {
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _twoFactorEnabled = false;
  bool _loginAlertsEnabled = false;
  List<String> _history = const [];
  bool _prefsLoaded = false;

  bool _changingPassword = false;
  String? _passwordError;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _loadPreferences(String uid) {
    if (_prefsLoaded) return;
    _prefsLoaded = true;
    final store = ref.read(securityPreferencesProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final twoFactor = await store.getTwoFactorEnabled(uid);
      final loginAlerts = await store.getLoginAlertsEnabled(uid);
      final history = await store.getSecurityHistory(uid);
      if (mounted) {
        setState(() {
          _twoFactorEnabled = twoFactor;
          _loginAlertsEnabled = loginAlerts;
          _history = history;
        });
      }
    });
  }

  Future<void> _toggleTwoFactor(bool value) async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    setState(() => _twoFactorEnabled = value);
    await ref.read(securityPreferencesProvider).setTwoFactorEnabled(uid, value);
  }

  Future<void> _toggleLoginAlerts(bool value) async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    setState(() => _loginAlertsEnabled = value);
    await ref.read(securityPreferencesProvider).setLoginAlertsEnabled(uid, value);
  }

  Future<void> _deleteAccount() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    await FirebaseAuth.instance.signOut();
    if (mounted) context.go('/login');
  }

  Widget _buildTwoFactorSection(bool isDark, bool enabled) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight),
      ),
      child: Column(
        children: [
          _toggleRow(
            icon: AppIcons.shieldCheck,
            title: 'İki Faktörlü Doğrulama',
            subtitle: 'Hesabınıza ekstra güvenlik katmanı ekleyin',
            value: _twoFactorEnabled,
            enabled: enabled,
            onChanged: _toggleTwoFactor,
            isDark: isDark,
          ),
          const SizedBox(height: 16),
          _toggleRow(
            icon: AppIcons.bell,
            title: 'Giriş Bildirimleri',
            subtitle: 'Yeni cihazdan giriş yapıldığında e-posta bildirimi alın',
            value: _loginAlertsEnabled,
            enabled: enabled,
            onChanged: _toggleLoginAlerts,
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _toggleRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required bool enabled,
    required ValueChanged<bool> onChanged,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: isDark ? AppColors.onSurfaceDark : AppColors.onSurfaceLight),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppColors.onSurfaceDark : AppColors.onSurfaceLight,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? AppColors.onSurfaceVariantDark : AppColors.onSurfaceVariantLight,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeThumbColor: AppColors.primaryContainerLight,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildPasswordSection(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight),
      ),
      child: Column(
        children: [
          TextField(
            controller: _currentPasswordController,
            decoration: const InputDecoration(
              labelText: 'Mevcut Şifre',
              border: OutlineInputBorder(),
            ),
            obscureText: true,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _newPasswordController,
            decoration: const InputDecoration(
              labelText: 'Yeni Şifre',
              border: OutlineInputBorder(),
            ),
            obscureText: true,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _confirmPasswordController,
            decoration: const InputDecoration(
              labelText: 'Şifreyi Tekrar',
              border: OutlineInputBorder(),
            ),
            obscureText: true,
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _changingPassword ? null : _changePassword,
            child: _changingPassword
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Değiştir'),
          ),
        ],
      ),
    );
  }

  Future<void> _changePassword() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    setState(() => _changingPassword = true);
    // Implementation would go here
    setState(() => _changingPassword = false);
  }

  Widget _buildActiveSessions(bool isDark) {
    // Implementation would go here
    return const Text('Aktif Oturumlar');
  }

  Widget _buildSecurityHistory(bool isDark) {
    // Implementation would go here
    return const Text('Güvenlik Geçmişi');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final uid = ref.watch(currentUidProvider);
    if (uid != null) _loadPreferences(uid);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Güvenlik',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.onSurfaceDark : AppColors.onSurfaceLight,
            ),
          ),
          const SizedBox(height: 32),
          _buildTwoFactorSection(isDark, _twoFactorEnabled),
          const SizedBox(height: 32),
          _buildPasswordSection(isDark),
          const SizedBox(height: 32),
          _buildActiveSessions(isDark),
          const SizedBox(height: 20),
          _buildSecurityHistory(isDark),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: () => _deleteAccount(),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('Hesabı Sil'),
          ),
        ],
      ),
    );
  }
}