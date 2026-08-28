import 'package:cloud_firestore/cloud_firestore.dart';

class BillModel {
  final String id;
  final String userId;
  final String billerName;
  final String category;
  final double amount;
  final DateTime dueDate;
  final String recurrence; // one-time, monthly, yearly
  final String status; // pending, paid, overdue
  final bool autopay;
  final String notes;
  final DateTime createdAt;

  BillModel({
    required this.id,
    required this.userId,
    required this.billerName,
    required this.category,
    required this.amount,
    required this.dueDate,
    required this.recurrence,
    required this.status,
    this.autopay = false,
    this.notes = '',
    required this.createdAt,
  });

  factory BillModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return BillModel(
      id: doc.id,
      userId: data['userId'] ?? '',
      billerName: data['billerName'] ?? '',
      category: data['category'] ?? '',
      amount: (data['amount'] ?? 0).toDouble(),
      dueDate: (data['dueDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      recurrence: data['recurrence'] ?? 'one-time',
      status: data['status'] ?? 'pending',
      autopay: data['autopay'] ?? false,
      notes: data['notes'] ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'billerName': billerName,
      'category': category,
      'amount': amount,
      'dueDate': Timestamp.fromDate(dueDate),
      'recurrence': recurrence,
      'status': status,
      'autopay': autopay,
      'notes': notes,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  BillModel copyWith({
    String? id,
    String? userId,
    String? billerName,
    String? category,
    double? amount,
    DateTime? dueDate,
    String? recurrence,
    String? status,
    bool? autopay,
    String? notes,
    DateTime? createdAt,
  }) {
    return BillModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      billerName: billerName ?? this.billerName,
      category: category ?? this.category,
      amount: amount ?? this.amount,
      dueDate: dueDate ?? this.dueDate,
      recurrence: recurrence ?? this.recurrence,
      status: status ?? this.status,
      autopay: autopay ?? this.autopay,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
