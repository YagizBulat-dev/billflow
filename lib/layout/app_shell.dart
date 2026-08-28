import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/theme/app_icons.dart';
import '../core/theme/app_colors.dart';
import '../core/constants/app_constants.dart';
import '../core/theme/theme_provider.dart';
import '../shared/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppShell extends ConsumerWidget {
  final Widget child;
  final String currentRoute;

  const AppShell({super.key, required this.child, required this.currentRoute});

  NavItem? _getNavItemFromRoute(String route) {
    if (route.startsWith('/dashboard')) return NavItem.dashboard;
    if (route.startsWith('/bills')) return NavItem.bills;
    if (route.startsWith('/reports')) return NavItem.reports;
    if (route.startsWith('/subscriptions')) return NavItem.subscriptions;
    if (route.startsWith('/payments')) return NavItem.payments;
    if (route.startsWith('/budget')) return NavItem.budget;
    if (route.startsWith('/settings/accounts')) return NavItem.accounts;
    if (route.startsWith('/settings/integrations')) return NavItem.integrations;
    if (route.startsWith('/settings/notifications')) {
      return NavItem.notifications;
    }
    if (route.startsWith('/settings/security')) return NavItem.security;
    if (route.startsWith('/settings/profile')) return NavItem.profile;
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth > 1024;
    final isMedium = screenWidth > 768 && screenWidth <= 1024;
    final activeItem = _getNavItemFromRoute(currentRoute);
    final themeMode = ref.watch(themeProvider);
    final isDark = themeMode == ThemeMode.dark;

    return Scaffold(
      backgroundColor: isDark
          ? AppColors.backgroundDark
          : AppColors.backgroundLight,
      body: Row(
        children: [
          if (isWide) _buildSidebar(context, ref, activeItem, isDark),
          Expanded(
            child: Column(
              children: [
                _buildTopBar(context, ref, isWide, isMedium, themeMode),
                Expanded(child: child),
              ],
            ),
          ),
        ],
      ),
      drawer: !isWide ? _buildDrawer(context, ref, activeItem, isDark) : null,
    );
  }

  Widget _buildSidebar(
    BuildContext context,
    WidgetRef ref,
    NavItem? activeItem,
    bool isDark,
  ) {
    final sidebarBg = isDark ? AppColors.sidebarBg : AppColors.sidebarBgLight;
    final sidebarActiveBg = isDark
        ? AppColors.sidebarActive
        : AppColors.sidebarActiveLight;
    final titleColor = isDark ? Colors.white : AppColors.onSurfaceLight;
    final subtitleColor = isDark
        ? Colors.white54
        : AppColors.onSurfaceVariantLight;
    final groupLabelColor = isDark
        ? Colors.white38
        : AppColors.onSurfaceVariantLight;
    final aiDescColor = isDark
        ? Colors.white70
        : AppColors.onSurfaceVariantLight;
    final aiBorderColor = isDark
        ? Colors.white.withValues(alpha: 0.05)
        : AppColors.cardBorderLight;

    return Container(
      width: 280,
      color: sidebarBg,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primaryContainerLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    AppIcons.workflow,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'BillFlow',
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'FINANCIAL CO-PILOT',
                      style: TextStyle(
                        color: subtitleColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w400,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final group in navGroups) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                    child: Text(
                      group.label.toUpperCase(),
                      style: TextStyle(
                        color: groupLabelColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                  for (final item in group.items)
                    _buildNavItem(context, item, activeItem == item, isDark),
                  const SizedBox(height: 16),
                ],
                const SizedBox(height: 16),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: sidebarActiveBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: aiBorderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            AppIcons.sparkles,
                            size: 18,
                            color: AppColors.primaryContainerLight,
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'AI ASİSTANINA SOR',
                            style: TextStyle(
                              color: AppColors.primaryContainerLight,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.05,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Anlık harcama ve bütçe cevapları',
                        style: TextStyle(color: aiDescColor, fontSize: 11),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => context.go('/ai-assistant'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryContainerLight,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: const Text(
                            'Sohbeti Başlat',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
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
          ),
          _buildUserProfile(context, ref, isDark),
        ],
      ),
    );
  }

  Widget _buildNavItem(
    BuildContext context,
    NavItem item,
    bool isActive,
    bool isDark,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: _NavItemWidget(item: item, isActive: isActive, isDark: isDark),
    );
  }

  Widget _buildDrawer(
    BuildContext context,
    WidgetRef ref,
    NavItem? activeItem,
    bool isDark,
  ) {
    return Drawer(
      backgroundColor: isDark ? AppColors.sidebarBg : AppColors.sidebarBgLight,
      child: _buildSidebar(context, ref, activeItem, isDark),
    );
  }

  Widget _buildUserProfile(BuildContext context, WidgetRef ref, bool isDark) {
    final user = ref.watch(currentUserProvider).valueOrNull;
    final displayName = user?.displayName ?? 'Kullanıcı';
    final email = user?.email ?? '';
    final initials = displayName
        .split(' ')
        .map((e) => e.isNotEmpty ? e[0] : '')
        .take(2)
        .join()
        .toUpperCase();

    final borderColor = isDark ? Colors.white54 : AppColors.cardBorderLight;
    final nameColor = isDark ? Colors.white : AppColors.onSurfaceLight;
    final emailColor = isDark
        ? Colors.white38
        : AppColors.onSurfaceVariantLight;
    final logoutColor = isDark
        ? Colors.white38
        : AppColors.onSurfaceVariantLight;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: borderColor, width: 0.5)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.primaryContainerLight,
            child: Text(
              initials,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  style: TextStyle(
                    color: nameColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  email,
                  style: TextStyle(color: emailColor, fontSize: 10),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.logout, color: logoutColor, size: 20),
            onPressed: () async {
              await FirebaseAuth.instance.signOut();
              if (context.mounted) context.go('/login');
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    WidgetRef ref,
    bool isWide,
    bool isMedium,
    ThemeMode themeMode,
  ) {
    final title = _getTitleFromRoute(currentRoute);

    return Container(
      height: 80,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: themeMode == ThemeMode.dark
            ? AppColors.surfaceDark
            : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: themeMode == ThemeMode.dark
                ? AppColors.cardBorderDark
                : AppColors.cardBorderLight,
          ),
        ),
      ),
      child: Row(
        children: [
          if (!isWide)
            Builder(
              builder: (context) => IconButton(
                icon: const Icon(Icons.menu),
                onPressed: () => Scaffold.of(context).openDrawer(),
              ),
            ),
          Text(
            title,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.01,
              color: themeMode == ThemeMode.dark
                  ? AppColors.onSurfaceDark
                  : AppColors.onSurfaceLight,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.success,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Canlı',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: AppColors.success,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          IconButton(
            icon: Icon(
              themeMode == ThemeMode.dark ? AppIcons.sun : AppIcons.moon,
              size: 20,
            ),
            onPressed: () => ref.read(themeProvider.notifier).toggleTheme(),
          ),
          IconButton(
            icon: const Icon(AppIcons.bell, size: 20),
            onPressed: () {},
          ),
        ],
      ),
    );
  }

  String _getTitleFromRoute(String route) {
    if (route.startsWith('/dashboard')) return 'Kontrol Paneli';
    if (route.startsWith('/bills')) return 'Faturalarım';
    if (route.startsWith('/reports')) return 'Raporlar & İçgörüler';
    if (route.startsWith('/subscriptions')) return 'Abonelikler';
    if (route.startsWith('/payments')) return 'Ödemeler';
    if (route.startsWith('/budget')) return 'Bütçe Planlama';
    if (route.startsWith('/settings/accounts')) return 'Hesaplar';
if (route.startsWith('/settings/integrations')) return 'Entegrasyonlar';
    if (route.startsWith('/settings/notifications')) return 'Bildirimler';
    if (route.startsWith('/settings/security')) return 'Güvenlik';
    if (route.startsWith('/settings/profile')) return 'Profil';
    return 'BillFlow';
  }
}

class _NavItemWidget extends StatefulWidget {
  final NavItem item;
  final bool isActive;
  final bool isDark;
  const _NavItemWidget({
    required this.item,
    required this.isActive,
    required this.isDark,
  });
  @override
  State<_NavItemWidget> createState() => _NavItemWidgetState();
}

class _NavItemWidgetState extends State<_NavItemWidget> {
  bool _isHovered = false;
  @override
  Widget build(BuildContext context) {
    final route = getNavRoute(widget.item);
    final icon = getNavIcon(widget.item);
    final label = getNavLabel(widget.item);
    final isDark = widget.isDark;

    final activeBg = isDark
        ? AppColors.sidebarActive
        : AppColors.sidebarActiveLight;
    final hoverBg = isDark
        ? Colors.white.withValues(alpha: 0.05)
        : AppColors.primaryContainerLight.withValues(alpha: 0.06);
    final iconColor = widget.isActive
        ? (isDark ? Colors.white : AppColors.primaryContainerLight)
        : (_isHovered
              ? (isDark ? Colors.white70 : AppColors.onSurfaceDark)
              : (isDark ? Colors.white54 : AppColors.onSurfaceVariantLight));
    final textColor = iconColor;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => context.go(route),
          borderRadius: BorderRadius.circular(8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.ease,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: widget.isActive
                ? BoxDecoration(
                    color: activeBg,
                    borderRadius: BorderRadius.circular(8),
                    border: const Border(
                      left: BorderSide(
                        color: AppColors.sidebarBorder,
                        width: 4,
                      ),
                    ),
                  )
                : (_isHovered
                      ? BoxDecoration(
                          color: hoverBg,
                          borderRadius: BorderRadius.circular(8),
                        )
                      : null),
            child: Row(
              children: [
                Icon(icon, size: 20, color: iconColor),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
