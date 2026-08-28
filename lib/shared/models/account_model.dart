import 'package:cloud_firestore/cloud_firestore.dart';

/// A bank / financial account linked to a user, persisted under
/// `users/{uid}/accounts`.
class AccountModel {
  final String id;
  final String userId;
  final String name;
  final String bank;
  final double balance;
  final bool isConnected;
  final String type; // checking, savings, credit_card
  final DateTime? lastSyncAt;
  final DateTime createdAt;

  AccountModel({
    required this.id,
    required this.userId,
    required this.name,
    required this.bank,
    this.balance = 0,
    this.isConnected = true,
    this.type = 'checking',
    this.lastSyncAt,
    required this.createdAt,
  });

  /// Tolerates documents written by older clients or seeds: missing or
  /// unexpectedly-typed fields degrade to safe defaults instead of throwing.
  factory AccountModel.fromFirestore(DocumentSnapshot doc) {
    return AccountModel.fromMap(doc.data() as Map<String, dynamic>, id: doc.id);
  }

  /// Parses a raw Firestore document map (see [fromFirestore]). Kept separate
  /// so parsing can be unit-tested without constructing a Firestore snapshot.
  factory AccountModel.fromMap(Map<String, dynamic> data, {String id = ''}) {
    final rawBalance = data['balance'];
    final rawIsConnected = data['isConnected'];
    return AccountModel(
      id: id,
      userId: data['userId'] ?? '',
      name: data['name'] ?? '',
      bank: data['bank'] ?? '',
      balance: rawBalance is num ? rawBalance.toDouble() : 0,
      isConnected: rawIsConnected is bool ? rawIsConnected : true,
      type: data['type'] is String ? data['type'] as String : 'checking',
      lastSyncAt: _toTimestampOrNull(data['lastSyncAt']),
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
      'bank': bank,
      'balance': balance,
      'isConnected': isConnected,
      'type': type,
      'lastSyncAt': lastSyncAt == null ? null : Timestamp.fromDate(lastSyncAt!),
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  AccountModel copyWith({
    String? id,
    String? userId,
    String? name,
    String? bank,
    double? balance,
    bool? isConnected,
    String? type,
    DateTime? lastSyncAt,
    DateTime? createdAt,
  }) {
    return AccountModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      bank: bank ?? this.bank,
      balance: balance ?? this.balance,
      isConnected: isConnected ?? this.isConnected,
      type: type ?? this.type,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
