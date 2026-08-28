import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/account_model.dart';

/// User-scoped persistence for linked financial accounts.
abstract interface class AccountRepository {
  Stream<List<AccountModel>> watchAccounts(String userId);

  Future<void> addAccount(String userId, AccountModel account);

  Future<void> updateAccount(String userId, AccountModel account);

  Future<void> deleteAccount(String userId, String accountId);
}

/// Firestore-backed [AccountRepository]. Every record lives under
/// `users/{uid}/accounts` and is protected by the Firestore rules.
final class FirestoreAccountRepository implements AccountRepository {
  FirestoreAccountRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _accounts(String userId) =>
      _db.collection('users').doc(userId).collection('accounts');

  @override
  Stream<List<AccountModel>> watchAccounts(String userId) {
    return _accounts(userId).snapshots().map(
      (snap) => snap.docs.map((d) => AccountModel.fromFirestore(d)).toList(),
    );
  }

  @override
  Future<void> addAccount(String userId, AccountModel account) async {
    await _accounts(userId).add(account.toMap());
  }

  @override
  Future<void> updateAccount(String userId, AccountModel account) async {
    await _accounts(userId).doc(account.id).update(account.toMap());
  }

  @override
  Future<void> deleteAccount(String userId, String accountId) async {
    await _accounts(userId).doc(accountId).delete();
  }
}
