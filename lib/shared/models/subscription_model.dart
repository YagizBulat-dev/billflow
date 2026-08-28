import 'package:cloud_firestore/cloud_firestore.dart';

class SubscriptionModel {
  final String id;
  final String userId;
  final String billId;
  final String serviceName;
  final String category;
  final double amount;
  final String billingCycle; // monthly, yearly
  final bool isActive;
  final DateTime nextBillingDate;
  final List<double> priceHistory;
  final DateTime createdAt;

  SubscriptionModel({
    required this.id,
    required this.userId,
    required this.billId,
    required this.serviceName,
    required this.category,
    required this.amount,
    required this.billingCycle,
    this.isActive = true,
    required this.nextBillingDate,
    this.priceHistory = const [],
    required this.createdAt,
  });

  factory SubscriptionModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return SubscriptionModel(
      id: doc.id,
      userId: data['userId'] ?? '',
      billId: data['billId'] ?? '',
      serviceName: data['serviceName'] ?? '',
      category: data['category'] ?? '',
      amount: (data['amount'] ?? 0).toDouble(),
      billingCycle: data['billingCycle'] ?? 'monthly',
      isActive: data['isActive'] ?? true,
      nextBillingDate:
          (data['nextBillingDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      priceHistory:
          (data['priceHistory'] as List<dynamic>?)
              ?.map((e) => (e as num).toDouble())
              .toList() ??
          [],
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'billId': billId,
      'serviceName': serviceName,
      'category': category,
      'amount': amount,
      'billingCycle': billingCycle,
      'isActive': isActive,
      'nextBillingDate': Timestamp.fromDate(nextBillingDate),
      'priceHistory': priceHistory,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  SubscriptionModel copyWith({
    String? id,
    String? userId,
    String? billId,
    String? serviceName,
    String? category,
    double? amount,
    String? billingCycle,
    bool? isActive,
    DateTime? nextBillingDate,
    List<double>? priceHistory,
    DateTime? createdAt,
  }) {
    return SubscriptionModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      billId: billId ?? this.billId,
      serviceName: serviceName ?? this.serviceName,
      category: category ?? this.category,
      amount: amount ?? this.amount,
      billingCycle: billingCycle ?? this.billingCycle,
      isActive: isActive ?? this.isActive,
      nextBillingDate: nextBillingDate ?? this.nextBillingDate,
      priceHistory: priceHistory ?? this.priceHistory,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
