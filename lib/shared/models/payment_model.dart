import 'package:cloud_firestore/cloud_firestore.dart';

class PaymentModel {
  final String id;
  final String userId;
  final String billId;
  final String? scheduledPaymentId;
  final DateTime paidDate;
  final double amountPaid;
  final String method;

  PaymentModel({
    required this.id,
    required this.userId,
    required this.billId,
    this.scheduledPaymentId,
    required this.paidDate,
    required this.amountPaid,
    this.method = 'bank_transfer',
  });

  factory PaymentModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return PaymentModel(
      id: doc.id,
      userId: data['userId'] ?? '',
      billId: data['billId'] ?? '',
      scheduledPaymentId: data['scheduledPaymentId'] as String?,
      paidDate: (data['paidDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      amountPaid: (data['amountPaid'] ?? 0).toDouble(),
      method: data['method'] ?? 'bank_transfer',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'billId': billId,
      'scheduledPaymentId': scheduledPaymentId,
      'paidDate': Timestamp.fromDate(paidDate),
      'amountPaid': amountPaid,
      'method': method,
    };
  }
}
