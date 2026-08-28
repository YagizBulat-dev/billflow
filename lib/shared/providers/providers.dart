import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/account_model.dart';
import '../models/integration_model.dart';
import '../models/models.dart';
import '../repositories/account_repository.dart';
import '../repositories/integration_repository.dart';
import '../repositories/profile_repository.dart';
import '../services/delete_account_service.dart';
import '../services/firestore_service.dart';
import '../services/security_service.dart';
import '../services/settings_preferences_store.dart';
import '../services/user_data_cleanup_service.dart';
import '../services/agent_service.dart';

final firestoreServiceProvider = Provider<FirestoreService>((ref) {
  return FirestoreService();
});

final currentUserProvider = StreamProvider<User?>((ref) {
  return FirebaseAuth.instance.authStateChanges();
});

/// UID of the signed-in user, or null when signed out. Kept separate so widget
/// tests can drive UID-scoped features without faking a Firebase `User`.
final currentUidProvider = Provider<String?>((ref) {
  return ref.watch(currentUserProvider).valueOrNull?.uid;
});

final userModelProvider = FutureProvider<UserModel?>((ref) async {
  final authState = ref.watch(currentUserProvider);
  final user = authState.valueOrNull;
  if (user == null) return null;
  final service = ref.read(firestoreServiceProvider);
  var model = await service.getUser(user.uid);
  if (model == null) {
    model = UserModel(
      uid: user.uid,
      displayName: user.displayName ?? '',
      email: user.email ?? '',
      createdAt: DateTime.now(),
    );
    await service.createUser(model);
  }
  return model;
});

final billsProvider = StreamProvider<List<BillModel>>((ref) {
  final authState = ref.watch(currentUserProvider);
  final user = authState.valueOrNull;
  if (user == null) return const Stream.empty();
  return ref.read(firestoreServiceProvider).watchBills(user.uid);
});

final subscriptionsProvider = StreamProvider<List<SubscriptionModel>>((ref) {
  final authState = ref.watch(currentUserProvider);
  final user = authState.valueOrNull;
  if (user == null) return const Stream.empty();
  return ref.read(firestoreServiceProvider).watchSubscriptions(user.uid);
});

final paymentsProvider = StreamProvider<List<PaymentModel>>((ref) {
  final authState = ref.watch(currentUserProvider);
  final user = authState.valueOrNull;
  if (user == null) return const Stream.empty();
  return ref.read(firestoreServiceProvider).watchPayments(user.uid);
});

final scheduledPaymentsProvider = StreamProvider<List<ScheduledPaymentModel>>((
  ref,
) {
  final authState = ref.watch(currentUserProvider);
  final user = authState.valueOrNull;
  if (user == null) return const Stream.empty();
  return ref.read(firestoreServiceProvider).watchScheduledPayments(user.uid);
});

final budgetsProvider = StreamProvider<List<BudgetModel>>((ref) {
  final authState = ref.watch(currentUserProvider);
  final user = authState.valueOrNull;
  if (user == null) return const Stream.empty();
  final now = DateTime.now();
  return ref
      .read(firestoreServiceProvider)
      .watchBudgets(user.uid, month: now.month, year: now.year);
});

final allBudgetsProvider = StreamProvider<List<BudgetModel>>((ref) {
  final authState = ref.watch(currentUserProvider);
  final user = authState.valueOrNull;
  if (user == null) return const Stream.empty();
  return ref.read(firestoreServiceProvider).watchBudgets(user.uid);
});

final authActionsProvider = Provider<AuthActions>((ref) {
  return AuthActions();
});

class AuthActions {
  Future<void> signIn(String email, String password) async {
    await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  Future<void> signUp(String email, String password, String name) async {
    final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    await cred.user?.updateDisplayName(name);
  }

  Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
  }
}

/// UID-scoped full Agent Harness composition for the assistant.
final agentControllerProvider = Provider.autoDispose<AssistantAgentServices?>((
  ref,
) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return null;

  final services = createAssistantAgentServices(ref, user.uid);
  ref.onDispose(() {
    services.dispose();
  });
  return services;
});

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return FirestoreProfileRepository();
});

final userDataCleanupServiceProvider = Provider<UserDataCleanupService>((ref) {
  return FirestoreUserDataCleanupService();
});

final deleteAccountServiceProvider = Provider<DeleteAccountService>((ref) {
  return FirebaseDeleteAccountService(
    cleanup: ref.watch(userDataCleanupServiceProvider),
  );
});

final securityServiceProvider = Provider<SecurityService>((ref) {
  return FirebaseSecurityService();
});

final notificationPreferencesProvider = Provider<NotificationPreferencesStore>((
  ref,
) {
  return SharedPrefsNotificationPreferencesStore();
});

final securityPreferencesProvider = Provider<SecurityPreferencesStore>((ref) {
  return SharedPrefsSecurityPreferencesStore();
});

final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  return FirestoreAccountRepository();
});

/// Live list of the signed-in user's linked financial accounts.
final accountsProvider = StreamProvider<List<AccountModel>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return const Stream.empty();
  return ref.watch(accountRepositoryProvider).watchAccounts(uid);
});

final integrationRepositoryProvider = Provider<IntegrationRepository>((ref) {
  return FirestoreIntegrationRepository();
});

/// Live list of the signed-in user's integrations. Defaults are seeded once
/// when the user has no integration records yet.
final integrationsProvider = StreamProvider<List<IntegrationModel>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return const Stream.empty();
  final repo = ref.watch(integrationRepositoryProvider);
  return Stream<void>.fromFuture(
    repo.seedDefaultsIfEmpty(uid),
  ).asyncExpand((_) => repo.watchIntegrations(uid));
});
