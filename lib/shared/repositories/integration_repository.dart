import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/integration_model.dart';

/// A known integration that a user can connect, add, or edit.
class IntegrationCatalogEntry {
  const IntegrationCatalogEntry({
    required this.name,
    required this.type,
    required this.iconName,
  });

  final String name;
  final String type;
  final String iconName;
}

/// Default integrations shown to a brand-new user before they add their own.
const List<IntegrationCatalogEntry> integrationCatalog = [
  IntegrationCatalogEntry(
    name: 'Garanti BBVA',
    type: 'bank',
    iconName: 'building',
  ),
  IntegrationCatalogEntry(name: 'Akbank', type: 'bank', iconName: 'building'),
  IntegrationCatalogEntry(
    name: 'İş Bankası',
    type: 'bank',
    iconName: 'building',
  ),
  IntegrationCatalogEntry(name: 'Netflix', type: 'streaming', iconName: 'play'),
  IntegrationCatalogEntry(
    name: 'Spotify',
    type: 'streaming',
    iconName: 'music',
  ),
];

/// User-scoped persistence for third-party integrations.
abstract interface class IntegrationRepository {
  Stream<List<IntegrationModel>> watchIntegrations(String userId);

  /// Seeds [integrationCatalog] once when the user has no integration records.
  Future<void> seedDefaultsIfEmpty(String userId);

  Future<void> addIntegration(String userId, IntegrationModel integration);

  Future<void> updateIntegration(String userId, IntegrationModel integration);

  Future<void> deleteIntegration(String userId, String integrationId);

  Future<void> setConnected(
    String userId,
    String integrationId,
    bool connected,
  );
}

/// Firestore-backed [IntegrationRepository]. Every record lives under
/// `users/{uid}/integrations` and is protected by the Firestore rules.
final class FirestoreIntegrationRepository implements IntegrationRepository {
  FirestoreIntegrationRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _integrations(String userId) =>
      _db.collection('users').doc(userId).collection('integrations');

  @override
  Stream<List<IntegrationModel>> watchIntegrations(String userId) {
    return _integrations(userId).snapshots().map(
      (snap) =>
          snap.docs.map((d) => IntegrationModel.fromFirestore(d)).toList(),
    );
  }

  @override
  Future<void> seedDefaultsIfEmpty(String userId) async {
    final existing = await _integrations(userId).limit(1).get();
    if (existing.docs.isNotEmpty) return;
    final now = DateTime.now();
    final batch = _db.batch();
    for (final entry in integrationCatalog) {
      final ref = _integrations(userId).doc();
      batch.set(ref, {
        'userId': userId,
        'name': entry.name,
        'type': entry.type,
        'iconName': entry.iconName,
        'isConnected': false,
        'config': <String, dynamic>{},
        'connectedAt': null,
        'createdAt': Timestamp.fromDate(now),
      });
    }
    await batch.commit();
  }

  @override
  Future<void> addIntegration(
    String userId,
    IntegrationModel integration,
  ) async {
    await _integrations(userId).add(integration.toMap());
  }

  @override
  Future<void> updateIntegration(
    String userId,
    IntegrationModel integration,
  ) async {
    await _integrations(userId).doc(integration.id).update(integration.toMap());
  }

  @override
  Future<void> deleteIntegration(String userId, String integrationId) async {
    await _integrations(userId).doc(integrationId).delete();
  }

  @override
  Future<void> setConnected(
    String userId,
    String integrationId,
    bool connected,
  ) async {
    await _integrations(userId).doc(integrationId).update({
      'isConnected': connected,
      if (connected) 'connectedAt': Timestamp.now(),
    });
  }
}
