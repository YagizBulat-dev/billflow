import 'package:cloud_firestore/cloud_firestore.dart';

/// A third-party integration record for a user, persisted under
/// `users/{uid}/integrations`.
///
/// The connection itself is mocked (no real bank/streaming API is contacted);
/// the state is real and scoped to the authenticated user.
class IntegrationModel {
  final String id;
  final String userId;
  final String name;
  final String type; // bank, streaming, payment, productivity, other
  final String iconName;
  final bool isConnected;
  final Map<String, dynamic> config;
  final DateTime? connectedAt;
  final DateTime createdAt;

  IntegrationModel({
    required this.id,
    required this.userId,
    required this.name,
    this.type = 'other',
    this.iconName = 'plug',
    this.isConnected = false,
    this.config = const {},
    this.connectedAt,
    required this.createdAt,
  });

  /// Tolerates documents written by older clients or seeds: missing or
  /// unexpectedly-typed fields degrade to safe defaults instead of throwing.
  factory IntegrationModel.fromFirestore(DocumentSnapshot doc) {
    return IntegrationModel.fromMap(
      doc.data() as Map<String, dynamic>,
      id: doc.id,
    );
  }

  /// Parses a raw Firestore document map (see [fromFirestore]). Kept separate
  /// so parsing can be unit-tested without constructing a Firestore snapshot.
  factory IntegrationModel.fromMap(
    Map<String, dynamic> data, {
    String id = '',
  }) {
    final rawIsConnected = data['isConnected'];
    final rawConfig = data['config'];
    final rawType = data['type'];
    final rawIconName = data['iconName'];
    return IntegrationModel(
      id: id,
      userId: data['userId'] ?? '',
      name: data['name'] ?? '',
      type: rawType is String ? rawType : 'other',
      iconName: rawIconName is String ? rawIconName : 'plug',
      isConnected: rawIsConnected is bool ? rawIsConnected : false,
      config: rawConfig is Map ? rawConfig.cast<String, dynamic>() : const {},
      connectedAt: _toTimestampOrNull(data['connectedAt']),
      createdAt: _toTimestampOrNull(data['createdAt']) ?? DateTime.now(),
    );
  }

  static DateTime? _toTimestampOrNull(Object? value) {
    return switch (value) {
      Timestamp() => value.toDate(),
      DateTime() => value,
      _ => null,
    };
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'name': name,
      'type': type,
      'iconName': iconName,
      'isConnected': isConnected,
      'config': config,
      'connectedAt': connectedAt == null
          ? null
          : Timestamp.fromDate(connectedAt!),
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  IntegrationModel copyWith({
    String? id,
    String? userId,
    String? name,
    String? type,
    String? iconName,
    bool? isConnected,
    Map<String, dynamic>? config,
    DateTime? connectedAt,
    DateTime? createdAt,
  }) {
    return IntegrationModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      type: type ?? this.type,
      iconName: iconName ?? this.iconName,
      isConnected: isConnected ?? this.isConnected,
      config: config ?? this.config,
      connectedAt: connectedAt ?? this.connectedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
