import 'package:cloud_firestore/cloud_firestore.dart';

class ScheduledPaymentModel {
  final String id;
  final String userId;
  final String? billId;
  final String billerName;
  final String category;
  final double amount;
  final DateTime scheduledDate;
  final String method;
  final String status;
  final String source;
  final String? paymentId;
  final String notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;

  const ScheduledPaymentModel({
    required this.id,
    required this.userId,
    this.billId,
    required this.billerName,
    required this.category,
    required this.amount,
    required this.scheduledDate,
    required this.method,
    this.status = 'scheduled',
    this.source = 'manual',
    this.paymentId,
    this.notes = '',
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
    this.cancelledAt,
  });

  factory ScheduledPaymentModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    DateTime? date(String key) => (data[key] as Timestamp?)?.toDate();

    return ScheduledPaymentModel(
      id: doc.id,
      userId: data['userId'] ?? '',
      billId: (data['billId'] as String?)?.isEmpty == true
          ? null
          : data['billId'] as String?,
      billerName: data['billerName'] ?? '',
      category: data['category'] ?? '',
      amount: (data['amount'] ?? 0).toDouble(),
      scheduledDate: date('scheduledDate') ?? DateTime.now(),
      method: data['method'] ?? 'bank_transfer',
      status: data['status'] ?? 'scheduled',
      source: data['source'] ?? 'manual',
      paymentId: data['paymentId'] as String?,
      notes: data['notes'] ?? '',
      createdAt: date('createdAt') ?? DateTime.now(),
      updatedAt: date('updatedAt') ?? DateTime.now(),
      completedAt: date('completedAt'),
      cancelledAt: date('cancelledAt'),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'billId': billId,
      'billerName': billerName,
      'category': category,
      'amount': amount,
      'scheduledDate': Timestamp.fromDate(scheduledDate),
      'method': method,
      'status': status,
      'source': source,
      'paymentId': paymentId,
      'notes': notes,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
      'completedAt': completedAt == null
          ? null
          : Timestamp.fromDate(completedAt!),
      'cancelledAt': cancelledAt == null
          ? null
          : Timestamp.fromDate(cancelledAt!),
    };
  }

  ScheduledPaymentModel copyWith({
    String? status,
    String? paymentId,
    DateTime? updatedAt,
    DateTime? completedAt,
    DateTime? cancelledAt,
  }) {
    return ScheduledPaymentModel(
      id: id,
      userId: userId,
      billId: billId,
      billerName: billerName,
      category: category,
      amount: amount,
      scheduledDate: scheduledDate,
      method: method,
      status: status ?? this.status,
      source: source,
      paymentId: paymentId ?? this.paymentId,
      notes: notes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: completedAt ?? this.completedAt,
      cancelledAt: cancelledAt ?? this.cancelledAt,
    );
  }
}
