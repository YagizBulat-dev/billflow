import 'package:firebase_auth/firebase_auth.dart';
import 'user_data_cleanup_service.dart';

/// Deletes the signed-in user's account: Firestore data first, then the
/// Firebase Auth account.
///
/// Ordering reduces orphan risk:
/// 1. The caller supplies the current password (the UI collects it in the
///    strong confirmation dialog). The user is re-authenticated with it first,
///    so a wrong password fails before anything is deleted and the result of
///    `delete()` can never be `requires-recent-login`.
/// 2. Firestore data is cleaned recursively.
/// 3. The Auth account is deleted. If this final step fails, the user keeps a
///    recoverable (empty) account instead of inaccessible orphaned data.
abstract interface class DeleteAccountService {
  /// Deletes the current user's account. [password] is the user's current
  /// sign-in password used to re-authenticate before deletion; it may be
  /// omitted only when the account has no email/password credential, in which
  /// case a `requires-recent-login` failure surfaces to the caller.
  Future<void> deleteAccount({String? password});
}

final class FirebaseDeleteAccountService implements DeleteAccountService {
  FirebaseDeleteAccountService({required this._cleanup, FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  final UserDataCleanupService _cleanup;
  final FirebaseAuth _auth;

  @override
  Future<void> deleteAccount({String? password}) async {
    final user = _auth.currentUser;
    if (user == null) return;

    final email = user.email;
    if (email != null && email.isNotEmpty && (password?.isNotEmpty ?? false)) {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: password!),
      );
    }

    await _cleanup.cleanupAllUserData(user.uid);
    await user.delete();
  }
}
