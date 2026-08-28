import 'package:flutter/material.dart';
import '../theme/app_icons.dart';

enum NavItem {
  dashboard,
  bills,
  reports,
  subscriptions,
  payments,
  budget,
  profile,
  accounts,
  integrations,
  notifications,
  security,
}

class NavGroup {
  final String label;
  final List<NavItem> items;

  const NavGroup({required this.label, required this.items});
}

const List<NavGroup> navGroups = [
  NavGroup(
    label: 'Genel Bakış',
    items: [NavItem.dashboard, NavItem.bills, NavItem.reports],
  ),
  NavGroup(
    label: 'Finansal Yönetim',
    items: [NavItem.subscriptions, NavItem.payments, NavItem.budget],
  ),
  NavGroup(
    label: 'Ayarlar',
    items: [NavItem.profile, NavItem.accounts, NavItem.integrations, NavItem.notifications, NavItem.security],
  ),
];

IconData getNavIcon(NavItem item) {
  switch (item) {
    case NavItem.dashboard:
      return AppIcons.layoutDashboard;
    case NavItem.bills:
      return AppIcons.receipt;
    case NavItem.reports:
      return AppIcons.barChart3;
    case NavItem.subscriptions:
      return AppIcons.calendarDays;
    case NavItem.payments:
      return AppIcons.wallet;
    case NavItem.budget:
      return AppIcons.piggyBank;
    case NavItem.profile:
      return AppIcons.user;
    case NavItem.accounts:
      return AppIcons.users;
    case NavItem.integrations:
      return AppIcons.plug;
    case NavItem.notifications:
      return AppIcons.bell;
    case NavItem.security:
      return AppIcons.shield;
  }
}

String getNavLabel(NavItem item) {
  switch (item) {
    case NavItem.dashboard:
      return 'Kontrol Paneli';
    case NavItem.bills:
      return 'Faturalarım';
    case NavItem.reports:
      return 'Raporlar & İçgörüler';
    case NavItem.subscriptions:
      return 'Abonelikler';
    case NavItem.payments:
      return 'Ödemeler';
    case NavItem.budget:
      return 'Bütçe Planlama';
    case NavItem.profile:
      return 'Profil';
    case NavItem.accounts:
      return 'Hesaplar';
    case NavItem.integrations:
      return 'Entegrasyonlar';
    case NavItem.notifications:
      return 'Bildirimler';
    case NavItem.security:
      return 'Güvenlik';
  }
}

String getNavRoute(NavItem item) {
  switch (item) {
    case NavItem.dashboard:
      return '/dashboard';
    case NavItem.bills:
      return '/bills';
    case NavItem.reports:
      return '/reports';
    case NavItem.subscriptions:
      return '/subscriptions';
    case NavItem.payments:
      return '/payments';
    case NavItem.budget:
      return '/budget';
    case NavItem.profile:
      return '/settings/profile';
    case NavItem.accounts:
      return '/settings/accounts';
    case NavItem.integrations:
      return '/settings/integrations';
    case NavItem.notifications:
      return '/settings/notifications';
    case NavItem.security:
      return '/settings/security';
  }
}
