import 'package:firebase_auth/firebase_auth.dart';

/// Real account security actions backed by Firebase Auth.
abstract interface class SecurityService {
  /// Re-authenticates with the current password (verifying it) and then
  /// updates the password. Throws a [FirebaseAuthException] when the current
  /// password is wrong or the new one is rejected.
  Future<void> updatePassword({
    required String currentPassword,
    required String newPassword,
  });

  Future<void> signOut();
}

final class FirebaseSecurityService implements SecurityService {
  FirebaseSecurityService({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  @override
  Future<void> updatePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('Aktif bir oturum bulunamadı.');
    }
    final email = user.email;
    if (email == null || email.isEmpty) {
      throw StateError(
        'Bu hesabın e-posta kimliği yok; şifre güncellemesi desteklenmiyor.',
      );
    }
    // Verifies the current password and refreshes the sign-in window so the
    // updatePassword call below cannot fail with requires-recent-login.
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email, password: currentPassword),
    );
    await user.updatePassword(newPassword);
  }

  @override
  Future<void> signOut() => _auth.signOut();
}
