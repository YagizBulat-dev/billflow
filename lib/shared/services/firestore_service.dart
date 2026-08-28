import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/models.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // ─── User ──────────────────────────────────────────
  Future<void> createUser(UserModel user) async {
    await _db.collection('users').doc(user.uid).set(user.toMap());
  }

  Future<UserModel?> getUser(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    if (!doc.exists) return null;
    return UserModel.fromFirestore(doc);
  }

  Future<void> clearUserData(String userId) async {
    final collections = [
      'bills',
      'subscriptions',
      'payments',
      'budgets',
      'scheduledPayments',
    ];
    for (final col in collections) {
      final snap = await _db
          .collection('users')
          .doc(userId)
          .collection(col)
          .get();
      final batch = _db.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }

  // ─── Bills ─────────────────────────────────────────
  CollectionReference _bills(String userId) =>
      _db.collection('users').doc(userId).collection('bills');

  Stream<List<BillModel>> watchBills(String userId) {
    return _bills(userId)
        .orderBy('dueDate')
        .snapshots()
        .map(
          (snap) => snap.docs.map((d) => BillModel.fromFirestore(d)).toList(),
        );
  }

  Future<List<BillModel>> getBills(String userId) async {
    final snap = await _bills(userId).orderBy('dueDate').get();
    return snap.docs.map((d) => BillModel.fromFirestore(d)).toList();
  }

  Future<void> addBill(String userId, BillModel bill) async {
    await _bills(userId).add(bill.toMap());
  }

  Future<void> updateBill(String userId, BillModel bill) async {
    await _bills(userId).doc(bill.id).update(bill.toMap());
  }

  Future<void> deleteBill(String userId, String billId) async {
    await _bills(userId).doc(billId).delete();
  }

  // ─── Subscriptions ─────────────────────────────────
  CollectionReference _subscriptions(String userId) =>
      _db.collection('users').doc(userId).collection('subscriptions');

  Stream<List<SubscriptionModel>> watchSubscriptions(String userId) {
    return _subscriptions(userId).snapshots().map(
      (snap) =>
          snap.docs.map((d) => SubscriptionModel.fromFirestore(d)).toList(),
    );
  }

  Future<void> addSubscription(String userId, SubscriptionModel sub) async {
    await _subscriptions(userId).add(sub.toMap());
  }

  Future<void> updateSubscription(String userId, SubscriptionModel sub) async {
    await _subscriptions(userId).doc(sub.id).update(sub.toMap());
  }

  Future<void> deleteSubscription(String userId, String subId) async {
    await _subscriptions(userId).doc(subId).delete();
  }

  // ─── Payments ──────────────────────────────────────
  CollectionReference _payments(String userId) =>
      _db.collection('users').doc(userId).collection('payments');

  Stream<List<PaymentModel>> watchPayments(String userId) {
    return _payments(userId)
        .orderBy('paidDate', descending: true)
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((d) => PaymentModel.fromFirestore(d)).toList(),
        );
  }

  Future<void> addPayment(String userId, PaymentModel payment) async {
    await _payments(userId).add(payment.toMap());
  }

  /// Marks a bill paid and records the payment as one atomic operation.
  /// The deterministic payment id also makes retries safe for a bill.
  Future<void> markBillPaid(
    String userId,
    BillModel bill, {
    String method = 'bank_transfer',
  }) async {
    final billRef = _bills(userId).doc(bill.id);
    final paymentRef = _payments(userId).doc('bill_${bill.id}');

    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(billRef);
      if (!snapshot.exists) {
        throw StateError('Fatura bulunamadı');
      }

      final current = BillModel.fromFirestore(snapshot);
      if (current.status == 'paid') return;

      final payment = PaymentModel(
        id: paymentRef.id,
        userId: userId,
        billId: current.id,
        paidDate: DateTime.now(),
        amountPaid: current.amount,
        method: method,
      );
      transaction.update(billRef, {...current.toMap(), 'status': 'paid'});
      transaction.set(paymentRef, payment.toMap());
    });
  }

  // ─── Scheduled Payments ────────────────────────────
  CollectionReference _scheduledPayments(String userId) =>
      _db.collection('users').doc(userId).collection('scheduledPayments');

  Stream<List<ScheduledPaymentModel>> watchScheduledPayments(String userId) {
    return _scheduledPayments(userId)
        .orderBy('scheduledDate')
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => ScheduledPaymentModel.fromFirestore(doc))
              .toList(),
        );
  }

  Future<String> addScheduledPayment(
    String userId,
    ScheduledPaymentModel payment,
  ) async {
    final ref = _scheduledPayments(userId).doc();
    await ref.set(payment.toMap());
    return ref.id;
  }

  Future<void> updateScheduledPayment(
    String userId,
    ScheduledPaymentModel payment,
  ) async {
    await _scheduledPayments(userId).doc(payment.id).update(payment.toMap());
  }

  Future<void> cancelScheduledPayment(
    String userId,
    String scheduledPaymentId,
  ) async {
    final ref = _scheduledPayments(userId).doc(scheduledPaymentId);
    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) throw StateError('Planlı ödeme bulunamadı');
      final payment = ScheduledPaymentModel.fromFirestore(snapshot);
      if (payment.status == 'cancelled') return;
      if (payment.status == 'completed') {
        throw StateError('Tamamlanan ödeme iptal edilemez');
      }
      transaction.update(ref, {
        'status': 'cancelled',
        'cancelledAt': Timestamp.now(),
        'updatedAt': Timestamp.now(),
      });
    });
  }

  /// Completes a scheduled payment and links its Payment record to the order.
  Future<void> completeScheduledPayment(
    String userId,
    ScheduledPaymentModel scheduled,
  ) async {
    final scheduledRef = _scheduledPayments(userId).doc(scheduled.id);
    final paymentRef = _payments(userId).doc('scheduled_${scheduled.id}');
    final billRef = scheduled.billId == null
        ? null
        : _bills(userId).doc(scheduled.billId);

    await _db.runTransaction((transaction) async {
      final scheduledSnapshot = await transaction.get(scheduledRef);
      if (!scheduledSnapshot.exists) {
        throw StateError('Planlı ödeme bulunamadı');
      }

      final current = ScheduledPaymentModel.fromFirestore(scheduledSnapshot);
      if (current.status == 'completed') return;
      if (current.status == 'cancelled') {
        throw StateError('İptal edilen ödeme tamamlanamaz');
      }

      BillModel? bill;
      if (billRef != null) {
        final billSnapshot = await transaction.get(billRef);
        if (!billSnapshot.exists) throw StateError('Bağlı fatura bulunamadı');
        bill = BillModel.fromFirestore(billSnapshot);
        if (bill.status != 'paid') {
          transaction.update(billRef, {...bill.toMap(), 'status': 'paid'});
        }
      }

      final payment = PaymentModel(
        id: paymentRef.id,
        userId: userId,
        billId: bill?.id ?? current.billId ?? '',
        scheduledPaymentId: current.id,
        paidDate: DateTime.now(),
        amountPaid: current.amount,
        method: current.method,
      );
      transaction.set(paymentRef, payment.toMap());
      transaction.update(scheduledRef, {
        'status': 'completed',
        'paymentId': paymentRef.id,
        'completedAt': Timestamp.now(),
        'updatedAt': Timestamp.now(),
      });
    });
  }

  // ─── Budgets ───────────────────────────────────────
  CollectionReference _budgets(String userId) =>
      _db.collection('users').doc(userId).collection('budgets');

  Stream<List<BudgetModel>> watchBudgets(
    String userId, {
    int? month,
    int? year,
  }) {
    Query q = _budgets(userId);
    if (month != null) q = q.where('month', isEqualTo: month);
    if (year != null) q = q.where('year', isEqualTo: year);
    return q.snapshots().map(
      (snap) => snap.docs.map((d) => BudgetModel.fromFirestore(d)).toList(),
    );
  }

  Future<void> setBudget(String userId, BudgetModel budget) async {
    final existing = await _budgets(userId)
        .where('category', isEqualTo: budget.category)
        .where('month', isEqualTo: budget.month)
        .where('year', isEqualTo: budget.year)
        .get();
    if (existing.docs.isNotEmpty) {
      await _budgets(userId).doc(existing.docs.first.id).update(budget.toMap());
    } else {
      await _budgets(userId).add(budget.toMap());
    }
  }

  // ─── Categories ────────────────────────────────────
  Stream<List<CategoryModel>> watchCategories() {
    return _db
        .collection('categories')
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((d) => CategoryModel.fromFirestore(d)).toList(),
        );
  }

  // ─── Dashboard Aggregates ──────────────────────────
  Future<Map<String, double>> getDashboardStats(String userId) async {
    final bills = await getBills(userId);
    final now = DateTime.now();
    final thisMonth = bills.where(
      (b) => b.dueDate.month == now.month && b.dueDate.year == now.year,
    );

    double totalObligations = bills.fold<double>(
      0,
      (total, b) => total + b.amount,
    );
    double paidThisMonth = thisMonth
        .where((b) => b.status == 'paid')
        .fold<double>(0, (total, b) => total + b.amount);
    double upcomingPayments = thisMonth
        .where((b) => b.status == 'pending')
        .fold<double>(0, (total, b) => total + b.amount);

    return {
      'totalObligations': totalObligations,
      'paidThisMonth': paidThisMonth,
      'upcomingPayments': upcomingPayments,
    };
  }

  // ─── Seed Data ─────────────────────────────────────
  Future<void> seedDemoData(String userId) async {
    final now = DateTime.now();

    // Categories
    final categories = [
      {'name': 'Elektrik', 'icon': 'zap', 'color': 0xFFE8A33D},
      {'name': 'İnternet', 'icon': 'wifi', 'color': 0xFF1B6B6B},
      {'name': 'Kira', 'icon': 'home', 'color': 0xFF6366F1},
      {'name': 'Su', 'icon': 'droplets', 'color': 0xFF2DD4BF},
      {'name': 'Doğalgaz', 'icon': 'zap', 'color': 0xFFF59E0B},
      {'name': 'Sigorta', 'icon': 'shield', 'color': 0xFFA855F7},
      {'name': 'Telefon', 'icon': 'smartphone', 'color': 0xFF3B82F6},
      {'name': 'Market', 'icon': 'store', 'color': 0xFF22C55E},
      {'name': 'Ulaşım', 'icon': 'car', 'color': 0xFFEC4899},
      {'name': 'Eğitim', 'icon': 'description', 'color': 0xFF8B5CF6},
      {'name': 'Sağlık', 'icon': 'shieldCheck', 'color': 0xFF14B8A6},
      {'name': 'Eğlence', 'icon': 'play', 'color': 0xFFE57373},
      {'name': 'Yazılım', 'icon': 'monitor', 'color': 0xFF6366F1},
    ];
    for (final c in categories) {
      await _db.collection('categories').doc(c['name'] as String).set(c);
    }

    // ─── Bills (20 adet) ──────────────────────────────
    // Geçmiş ödenmiş faturalar (son 3 ay)
    final List<Map<String, dynamic>> pastPaidBills = [
      {
        'billerName': 'CK Enerji Boğaziçi',
        'category': 'Elektrik',
        'amount': 1240.0,
        'status': 'paid',
        'recurrence': 'monthly',
        'autopay': true,
        'notes': 'Otomatik ödeme ile ödendi',
      },
      {
        'billerName': 'Türk Telekom',
        'category': 'İnternet',
        'amount': 450.0,
        'status': 'paid',
        'recurrence': 'monthly',
        'autopay': true,
        'notes': '100 Mbps fiber',
      },
      {
        'billerName': 'Emlak Konut',
        'category': 'Kira',
        'amount': 6500.0,
        'status': 'paid',
        'recurrence': 'monthly',
        'autopay': true,
        'notes': 'Yıllık artış sonrası',
      },
      {
        'billerName': 'İSKİ',
        'category': 'Su',
        'amount': 312.0,
        'status': 'paid',
        'recurrence': 'monthly',
        'autopay': true,
        'notes': '',
      },
      {
        'billerName': 'İGDAŞ',
        'category': 'Doğalgaz',
        'amount': 890.0,
        'status': 'paid',
        'recurrence': 'monthly',
        'autopay': false,
        'notes': 'Kış dönemı faturası',
      },
    ];

    // Bekleyen faturalar (bu ay)
    final List<Map<String, dynamic>> pendingBills = [
      {
        'billerName': 'CK Enerji Boğaziçi',
        'category': 'Elektrik',
        'amount': 1380.0,
        'status': 'pending',
        'recurrence': 'monthly',
        'autopay': true,
        'notes': 'Yaz tarifesi',
      },
      {
        'billerName': 'Turkcell',
        'category': 'Telefon',
        'amount': 399.0,
        'status': 'pending',
        'recurrence': 'monthly',
        'autopay': true,
        'notes': 'Turbo 50 GB paket',
      },
      {
        'billerName': 'Anadolu Sigorta',
        'category': 'Sigorta',
        'amount': 2400.0,
        'status': 'pending',
        'recurrence': 'yearly',
        'autopay': false,
        'notes': 'Kasko sigortası yenileme',
      },
      {
        'billerName': 'CarrefourSA',
        'category': 'Market',
        'amount': 3400.0,
        'status': 'pending',
        'recurrence': 'monthly',
        'autopay': false,
        'notes': 'Aylık market alışveriş',
      },
      {
        'billerName': 'İSKİ',
        'category': 'Su',
        'amount': 285.0,
        'status': 'pending',
        'recurrence': 'monthly',
        'autopay': true,
        'notes': '',
      },
      {
        'billerName': 'İGDAŞ',
        'category': 'Doğalgaz',
        'amount': 620.0,
        'status': 'pending',
        'recurrence': 'monthly',
        'autopay': false,
        'notes': '',
      },
    ];

    // Gecikmiş faturalar
    final List<Map<String, dynamic>> overdueBills = [
      {
        'billerName': 'Türk Telekom',
        'category': 'İnternet',
        'amount': 450.0,
        'status': 'overdue',
        'recurrence': 'monthly',
        'autopay': false,
        'notes': 'Otomatik ödeme bozuldu, manuel ödeme gerekli',
      },
      {
        'billerName': 'TEDAŞ',
        'category': 'Elektrik',
        'amount': 580.0,
        'status': 'overdue',
        'recurrence': 'monthly',
        'autopay': false,
        'notes': 'İkametgah dışı fatura',
      },
    ];

    // Gelecek faturalar
    final List<Map<String, dynamic>> futureBills = [
      {
        'billerName': 'Emlak Konut',
        'category': 'Kira',
        'amount': 6500.0,
        'status': 'pending',
        'recurrence': 'monthly',
        'autopay': true,
        'notes': '',
      },
      {
        'billerName': 'CK Enerji Boğaziçi',
        'category': 'Elektrik',
        'amount': 1100.0,
        'status': 'pending',
        'recurrence': 'monthly',
        'autopay': true,
        'notes': '',
      },
      {
        'billerName': 'Türk Telekom',
        'category': 'İnternet',
        'amount': 450.0,
        'status': 'pending',
        'recurrence': 'monthly',
        'autopay': true,
        'notes': '',
      },
      {
        'billerName': 'İSKİ',
        'category': 'Su',
        'amount': 290.0,
        'status': 'pending',
        'recurrence': 'monthly',
        'autopay': true,
        'notes': '',
      },
      {
        'billerName': 'İGDAŞ',
        'category': 'Doğalgaz',
        'amount': 550.0,
        'status': 'pending',
        'recurrence': 'monthly',
        'autopay': false,
        'notes': '',
      },
      {
        'billerName': 'İstanbul Trafik',
        'category': 'Ulaşım',
        'amount': 1200.0,
        'status': 'pending',
        'recurrence': 'yearly',
        'autopay': false,
        'notes': 'Otopark ruhsat yenileme',
      },
      {
        'billerName': 'Udemy',
        'category': 'Eğitim',
        'amount': 299.0,
        'status': 'pending',
        'recurrence': 'yearly',
        'autopay': true,
        'notes': 'Pro plan',
      },
    ];

    final batch1 = _db.batch();

    // Geçmiş faturalar (3 ay öncesine dağıl)
    for (int i = 0; i < pastPaidBills.length; i++) {
      final b = pastPaidBills[i];
      final ref = _bills(userId).doc();
      final dueDate = DateTime(now.year, now.month - 1, (i * 4) + 5);
      batch1.set(ref, {
        'userId': userId,
        'billerName': b['billerName'],
        'category': b['category'],
        'amount': b['amount'],
        'dueDate': Timestamp.fromDate(dueDate),
        'recurrence': b['recurrence'],
        'status': b['status'],
        'autopay': b['autopay'],
        'notes': b['notes'],
        'createdAt': Timestamp.fromDate(now.subtract(const Duration(days: 60))),
      });
    }

    // Bekleyen faturalar (bu ay)
    for (int i = 0; i < pendingBills.length; i++) {
      final b = pendingBills[i];
      final ref = _bills(userId).doc();
      final dueDate = DateTime(now.year, now.month, now.day + (i * 3) + 1);
      batch1.set(ref, {
        'userId': userId,
        'billerName': b['billerName'],
        'category': b['category'],
        'amount': b['amount'],
        'dueDate': Timestamp.fromDate(dueDate),
        'recurrence': b['recurrence'],
        'status': b['status'],
        'autopay': b['autopay'],
        'notes': b['notes'],
        'createdAt': Timestamp.fromDate(now.subtract(const Duration(days: 15))),
      });
    }

    // Gecikmiş faturalar
    for (int i = 0; i < overdueBills.length; i++) {
      final b = overdueBills[i];
      final ref = _bills(userId).doc();
      final dueDate = DateTime(now.year, now.month, now.day - (i * 5) - 3);
      batch1.set(ref, {
        'userId': userId,
        'billerName': b['billerName'],
        'category': b['category'],
        'amount': b['amount'],
        'dueDate': Timestamp.fromDate(dueDate),
        'recurrence': b['recurrence'],
        'status': b['status'],
        'autopay': b['autopay'],
        'notes': b['notes'],
        'createdAt': Timestamp.fromDate(now.subtract(const Duration(days: 30))),
      });
    }

    await batch1.commit();

    final batch2 = _db.batch();

    // Gelecek faturalar (sonraki 1-3 ay)
    for (int i = 0; i < futureBills.length; i++) {
      final b = futureBills[i];
      final ref = _bills(userId).doc();
      final dueDate = DateTime(now.year, now.month + 1, (i * 4) + 5);
      batch2.set(ref, {
        'userId': userId,
        'billerName': b['billerName'],
        'category': b['category'],
        'amount': b['amount'],
        'dueDate': Timestamp.fromDate(dueDate),
        'recurrence': b['recurrence'],
        'status': b['status'],
        'autopay': b['autopay'],
        'notes': b['notes'],
        'createdAt': Timestamp.fromDate(now),
      });
    }

    await batch2.commit();

    // ─── Subscriptions (10 adet) ─────────────────────
    final subsData = [
      {
        'serviceName': 'Netflix',
        'category': 'Eğlence',
        'amount': 199.99,
        'billingCycle': 'monthly',
        'isActive': true,
        'history': [179.99, 189.99, 199.99],
      },
      {
        'serviceName': 'Spotify Premium',
        'category': 'Eğlence',
        'amount': 59.99,
        'billingCycle': 'monthly',
        'isActive': true,
        'history': [49.99, 59.99, 59.99],
      },
      {
        'serviceName': 'YouTube Premium',
        'category': 'Eğlence',
        'amount': 57.99,
        'billingCycle': 'monthly',
        'isActive': true,
        'history': [57.99, 57.99, 57.99],
      },
      {
        'serviceName': 'Microsoft 365',
        'category': 'Yazılım',
        'amount': 249.99,
        'billingCycle': 'yearly',
        'isActive': true,
        'history': [249.99, 229.99, 219.99],
      },
      {
        'serviceName': 'iCloud+',
        'category': 'Yazılım',
        'amount': 64.99,
        'billingCycle': 'yearly',
        'isActive': true,
        'history': [64.99, 64.99, 64.99],
      },
      {
        'serviceName': 'Adobe Creative Cloud',
        'category': 'Yazılım',
        'amount': 849.0,
        'billingCycle': 'monthly',
        'isActive': true,
        'history': [799.0, 849.0, 849.0],
      },
      {
        'serviceName': 'Canva Pro',
        'category': 'Yazılım',
        'amount': 299.99,
        'billingCycle': 'yearly',
        'isActive': true,
        'history': [249.99, 299.99, 299.99],
      },
      {
        'serviceName': 'NordVPN',
        'category': 'Yazılım',
        'amount': 179.0,
        'billingCycle': 'yearly',
        'isActive': true,
        'history': [149.0, 179.0, 179.0],
      },
      {
        'serviceName': 'Duolingo Super',
        'category': 'Eğitim',
        'amount': 229.99,
        'billingCycle': 'yearly',
        'isActive': true,
        'history': [199.99, 229.99, 229.99],
      },
      {
        'serviceName': 'Strava',
        'category': 'Sağlık',
        'amount': 199.99,
        'billingCycle': 'yearly',
        'isActive': false,
        'history': [199.99, 199.99, 199.99],
      },
    ];

    final batch3 = _db.batch();
    for (final s in subsData) {
      final ref = _subscriptions(userId).doc();
      batch3.set(ref, {
        'userId': userId,
        'billId': '',
        'serviceName': s['serviceName'],
        'category': s['category'],
        'amount': s['amount'],
        'billingCycle': s['billingCycle'],
        'isActive': s['isActive'],
        'nextBillingDate': Timestamp.fromDate(
          now.add(Duration(days: s['billingCycle'] == 'monthly' ? 14 : 120)),
        ),
        'priceHistory': s['history'],
        'createdAt': Timestamp.fromDate(
          now.subtract(const Duration(days: 180)),
        ),
      });
    }
    await batch3.commit();

    // ─── Budgets (8 adet) ────────────────────────────
    final budgetsData = [
      {'category': 'Kira', 'monthlyLimit': 7000.0},
      {'category': 'Elektrik', 'monthlyLimit': 1500.0},
      {'category': 'Su', 'monthlyLimit': 400.0},
      {'category': 'İnternet', 'monthlyLimit': 500.0},
      {'category': 'Market', 'monthlyLimit': 4500.0},
      {'category': 'Ulaşım', 'monthlyLimit': 2000.0},
      {'category': 'Abonelikler', 'monthlyLimit': 3000.0},
      {'category': 'Sağlık', 'monthlyLimit': 1000.0},
    ];

    final batch4 = _db.batch();
    for (final b in budgetsData) {
      final ref = _budgets(userId).doc();
      batch4.set(ref, {
        'userId': userId,
        'category': b['category'],
        'monthlyLimit': b['monthlyLimit'],
        'month': now.month,
        'year': now.year,
      });
    }
    await batch4.commit();

    // ─── Payments (20 adet - son 6 ay) ───────────────
    final paymentMethods = [
      'bank_transfer',
      'credit_card',
      'credit_card',
      'bank_transfer',
      'credit_card',
    ];
    final billerNames = [
      'CK Enerji Boğaziçi',
      'Türk Telekom',
      'Emlak Konut',
      'İSKİ',
      'İGDAŞ',
      'Turkcell',
      'CarrefourSA',
      'Anadolu Sigorta',
      'İstanbul Trafik',
      'Udemy',
    ];

    final batch5 = _db.batch();
    for (int i = 0; i < 20; i++) {
      final ref = _payments(userId).doc();
      final payDate = now.subtract(Duration(days: (i * 9) + 3));
      final amount = [
        1240,
        450,
        6500,
        312,
        890,
        399,
        3400,
        2400,
        1200,
        299,
        199,
        59,
        57,
        249,
        64,
        849,
        299,
        179,
        229,
        199,
      ];
      batch5.set(ref, {
        'userId': userId,
        'billId': '',
        'billName': billerNames[i % billerNames.length],
        'paidDate': Timestamp.fromDate(payDate),
        'amountPaid': amount[i].toDouble(),
        'method': paymentMethods[i % paymentMethods.length],
      });
    }
    await batch5.commit();
  }
}
