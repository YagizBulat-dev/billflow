import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Updates the signed-in user's profile in both Firebase Auth and Firestore.
abstract interface class ProfileRepository {
  Future<void> updateProfile({
    required String uid,
    required String displayName,
    String currency,
    String locale,
  });
}

final class FirestoreProfileRepository implements ProfileRepository {
  FirestoreProfileRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Future<void> updateProfile({
    required String uid,
    required String displayName,
    String currency = 'TRY',
    String locale = 'tr',
  }) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser != null && currentUser.displayName != displayName) {
      await currentUser.updateDisplayName(displayName);
    }
    await _db.collection('users').doc(uid).update({
      'displayName': displayName,
      'currency': currency,
      'locale': locale,
    });
  }
}
