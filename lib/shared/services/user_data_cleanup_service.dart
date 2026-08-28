import 'package:cloud_firestore/cloud_firestore.dart';

/// Recursively removes every document owned by a user under `users/{uid}`.
///
/// The schema is fixed and known, so instead of runtime collection discovery
/// (which was removed from the Firestore client SDK) it walks every known
/// subcollection explicitly: bills, subscriptions, payments, scheduledPayments,
/// budgets, accounts, integrations, aiSessions (with their nested runs /
/// messages / events / toolCalls), aiApprovals and aiToolGrants.
///
/// Deletes are paged with a bounded batch size so a `WriteBatch` never trips
/// Firestore's 500-write limit. Child documents are removed before their
/// parents, so a partial failure can never orphan nested data.
abstract interface class UserDataCleanupService {
  Future<void> cleanupAllUserData(String userId);
}

final class FirestoreUserDataCleanupService implements UserDataCleanupService {
  FirestoreUserDataCleanupService({
    FirebaseFirestore? firestore,
    this.batchLimit = 400,
  }) : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Writes per batch, comfortably under the 500-write limit so nested
  /// deletes inside each batch never overflow it.
  final int batchLimit;

  @override
  Future<void> cleanupAllUserData(String userId) async {
    final userRef = _db.collection('users').doc(userId);

    for (final topLevel in const [
      'bills',
      'subscriptions',
      'payments',
      'scheduledPayments',
      'budgets',
      'accounts',
      'integrations',
      'aiApprovals',
      'aiToolGrants',
    ]) {
      await _deleteCollection(userRef.collection(topLevel));
    }

    await _deleteAiSessions(userRef.collection('aiSessions'));
    await userRef.delete();
  }

  Future<void> _deleteAiSessions(CollectionReference<Object?> sessions) async {
    while (true) {
      final snapshot = await sessions.limit(batchLimit).get();
      if (snapshot.docs.isEmpty) break;

      final batch = _db.batch();
      for (final session in snapshot.docs) {
        final sessionRef = session.reference;

        await _deleteCollection(sessionRef.collection('messages'));

        // Runs hold nested events and toolCalls; delete those first, then the
        // run documents themselves.
        while (true) {
          final runs = await sessionRef
              .collection('runs')
              .limit(batchLimit)
              .get();
          if (runs.docs.isEmpty) break;
          final runBatch = _db.batch();
          for (final run in runs.docs) {
            await _deleteCollection(run.reference.collection('events'));
            await _deleteCollection(run.reference.collection('toolCalls'));
            runBatch.delete(run.reference);
          }
          await runBatch.commit();
          if (runs.docs.length < batchLimit) break;
        }

        batch.delete(sessionRef);
      }
      await batch.commit();
      if (snapshot.docs.length < batchLimit) break;
    }
  }

  Future<void> _deleteCollection(
    CollectionReference<Object?> collection,
  ) async {
    while (true) {
      final snapshot = await collection.limit(batchLimit).get();
      if (snapshot.docs.isEmpty) break;

      final batch = _db.batch();
      for (final doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();

      if (snapshot.docs.length < batchLimit) break;
    }
  }
}
