import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:go_router/go_router.dart';
import '../global_keys.dart';
import '../../layout/app_shell.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/signup_screen.dart';
import '../../features/dashboard/screens/dashboard_screen.dart';
import '../../features/bills/screens/bills_screen.dart';
import '../../features/subscriptions/screens/subscriptions_screen.dart';
import '../../features/payments/screens/payments_screen.dart';
import '../../features/budget/screens/budget_screen.dart';
import '../../features/reports/screens/reports_screen.dart';
import '../../features/ai_assistant/screens/ai_assistant_screen.dart';
import '../../features/settings/screens/accounts_screen.dart';
import '../../features/settings/screens/integrations_screen.dart';
import '../../features/settings/screens/notifications_screen.dart';
import '../../features/settings/screens/security_screen.dart';
import '../../features/settings/screens/profile_screen.dart';

final goRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/login',
  redirect: (context, state) {
    final signedIn = _isSignedIn;
    final authRoute =
        state.matchedLocation == '/login' || state.matchedLocation == '/signup';
    if (!signedIn && !authRoute) return '/login';
    if (signedIn && authRoute) return '/dashboard';
    return null;
  },
  routes: [
    GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
    GoRoute(path: '/signup', builder: (context, state) => const SignupScreen()),
    ShellRoute(
      builder: (context, state, child) {
        return AppShell(currentRoute: state.matchedLocation, child: child);
      },
      routes: [
        GoRoute(
          path: '/dashboard',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: DashboardScreen()),
        ),
        GoRoute(
          path: '/bills',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: BillsScreen()),
        ),
        GoRoute(
          path: '/subscriptions',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: SubscriptionsScreen()),
        ),
        GoRoute(
          path: '/payments',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: PaymentsScreen()),
        ),
        GoRoute(
          path: '/budget',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: BudgetScreen()),
        ),
        GoRoute(
          path: '/reports',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: ReportsScreen()),
        ),
        GoRoute(
          path: '/ai-assistant',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: AiAssistantScreen()),
        ),
        GoRoute(
          path: '/settings/accounts',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: AccountsScreen()),
        ),
        GoRoute(
          path: '/settings/integrations',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: IntegrationsScreen()),
        ),
        GoRoute(
          path: '/settings/notifications',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: NotificationsScreen()),
        ),
        GoRoute(
          path: '/settings/security',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: SecurityScreen()),
        ),
        GoRoute(
          path: '/settings/profile',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: ProfileScreen()),
        ),
      ],
    ),
  ],
);

bool get _isSignedIn {
  try {
    return Firebase.apps.isNotEmpty &&
        FirebaseAuth.instance.currentUser != null;
  } on Object {
    return false;
  }
}
