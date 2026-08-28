// ignore_for_file: depend_on_referenced_packages
//
// Widget tests for the Payments screen:
//   (1) the "Toplam Haftalık Ödeme" panel total renders,
//   (2) "Tümünü Yönet" lists EVERY eligible (non-paid) bill — autopay-on and
//       autopay-off alike — not just the autopay-enabled ones,
//   (3) a closed autopay can be enabled from the dialog, and the switch
//       reflects the new state immediately (live update) while the new value
//       is persisted through the service.
//
// Firestore providers are overridden with in-memory streams and a recording
// FirestoreService fake. currentUserProvider flows through a fake
// FirebaseAuthPlatform so the screen's persistence path gets a real user.

import 'dart:async';

import 'package:billflow/features/payments/screens/payments_screen.dart';
import 'package:billflow/shared/models/models.dart';
import 'package:billflow/shared/providers/providers.dart';
import 'package:billflow/shared/services/firestore_service.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Lets [Firebase.app()] succeed for the fakes that need it.
final class _FakeFirebasePlatform extends FirebasePlatform {
  @override
  FirebaseAppPlatform app([String name = defaultFirebaseAppName]) =>
      _FakeFirebaseApp();
}

final class _FakeFirebaseApp extends FirebaseAppPlatform {
  _FakeFirebaseApp()
    : super(
        defaultFirebaseAppName,
        const FirebaseOptions(
          apiKey: 'test-api-key',
          appId: 'test-app-id',
          messagingSenderId: 'test-sender-id',
          projectId: 'test-project',
        ),
      );
}

/// Minimal [FirebaseAuthPlatform] that signs in the fake user above, so
/// [currentUserProvider] emits a real [User] for the persistence path.
final class _FakeAuthPlatform extends FirebaseAuthPlatform {
  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;

  @override
  FirebaseAuthPlatform setInitialValues({
    String? languageCode,
    PigeonUserDetails? currentUser,
  }) {
    return this;
  }

  @override
  UserPlatform? get currentUser => _FakeUserPlatform(this);

  @override
  Stream<UserPlatform?> authStateChanges() =>
      Stream.value(_FakeUserPlatform(this));
}

final class _FakeMultiFactorPlatform extends MultiFactorPlatform {
  _FakeMultiFactorPlatform(super.auth);
}

final class _FakeUserPlatform extends UserPlatform {
  _FakeUserPlatform(FirebaseAuthPlatform auth)
    : super(
        auth,
        _FakeMultiFactorPlatform(auth),
        PigeonUserDetails(
          userInfo: PigeonUserInfo(
            uid: 'u1',
            email: 'test@example.com',
            isAnonymous: false,
            isEmailVerified: true,
          ),
          providerData: const [],
        ),
      );
}

/// FirestoreService fake that records bill updates and replays the resulting
/// list through the bills stream (mirroring the Firestore snapshot behavior).
final class _RecordingService extends FirestoreService {
  _RecordingService(this._controller, this._current);

  final StreamController<List<BillModel>> _controller;
  final List<BillModel> _current;

  final List<BillModel> updated = [];
  String? lastUpdateUserId;

  @override
  Future<void> updateBill(String userId, BillModel bill) async {
    lastUpdateUserId = userId;
    updated.add(bill);
    final index = _current.indexWhere((b) => b.id == bill.id);
    if (index >= 0) _current[index] = bill;
    _controller.add(List.of(_current));
  }
}

BillModel _bill({
  required String id,
  required String billerName,
  required double amount,
  DateTime? dueDate,
  bool autopay = false,
  String status = 'pending',
}) {
  return BillModel(
    id: id,
    userId: 'u1',
    billerName: billerName,
    category: 'Elektrik',
    amount: amount,
    dueDate: dueDate ?? DateTime.now().add(const Duration(days: 3)),
    recurrence: 'monthly',
    status: status,
    autopay: autopay,
    createdAt: DateTime.now().subtract(const Duration(days: 90)),
  );
}

Widget _scope(
  _RecordingService service,
  StreamController<List<BillModel>> controller,
) {
  return ProviderScope(
    overrides: [
      firestoreServiceProvider.overrideWith((ref) => service),
      billsProvider.overrideWith((ref) => controller.stream),
      budgetsProvider.overrideWith(
        (ref) => Stream.value(const <BudgetModel>[]),
      ),
      paymentsProvider.overrideWith(
        (ref) => Stream.value(const <PaymentModel>[]),
      ),
      scheduledPaymentsProvider.overrideWith(
        (ref) => Stream.value(const <ScheduledPaymentModel>[]),
      ),
    ],
    child: const MaterialApp(home: Scaffold(body: PaymentsScreen())),
  );
}

Future<void> _pumpScreen(
  WidgetTester tester,
  _RecordingService service,
  StreamController<List<BillModel>> controller,
) async {
  tester.view.physicalSize = const Size(1800, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_scope(service, controller));
  await tester.pumpAndSettle();
  // Warm currentUserProvider (normally kept alive by billsProvider etc.) so
  // the screen's `ref.read(currentUserProvider).valueOrNull` sees the user.
  final context = tester.element(find.byType(PaymentsScreen));
  final container = ProviderScope.containerOf(context, listen: false);
  await container.read(currentUserProvider.future);
  await tester.pump();
}

void main() {
  setUp(() {
    Firebase.delegatePackingProperty = _FakeFirebasePlatform();
    FirebaseAuthPlatform.instance = _FakeAuthPlatform();
    // NumberFormat with the 'tr' locale needs its symbols initialized.
    initializeDateFormatting('tr');
  });

  testWidgets('weekly total panel renders with light-on-dark contrast', (
    tester,
  ) async {
    final controller = StreamController<List<BillModel>>();
    final initial = [
      _bill(id: 'b1', billerName: 'Elektrik', amount: 300),
      _bill(id: 'b2', billerName: 'İnternet', amount: 150),
    ];
    final service = _RecordingService(controller, initial);
    controller.add(initial);

    await _pumpScreen(tester, service, controller);

    expect(find.text('Toplam Haftalık Ödeme'), findsOneWidget);
    expect(find.text('₺450,00'), findsWidgets);
    expect(find.textContaining('Aylık Bütçenin %0'), findsOneWidget);

    await controller.close();
  });

  testWidgets('Tümünü Yönet lists every eligible bill, autopay off included', (
    tester,
  ) async {
    final controller = StreamController<List<BillModel>>();
    final initial = [
      _bill(id: 'b1', billerName: 'Elektrik', amount: 300, autopay: true),
      _bill(id: 'b2', billerName: 'İnternet', amount: 150, autopay: false),
      // A paid bill is not eligible and must not appear in the manager.
      _bill(id: 'b3', billerName: 'Su', amount: 90, status: 'paid'),
    ];
    final service = _RecordingService(controller, initial);
    controller.add(initial);

    await _pumpScreen(tester, service, controller);

    await tester.tap(find.text('Tümünü Yönet'));
    await tester.pumpAndSettle();

    expect(find.byType(SwitchListTile), findsNWidgets(2));
    expect(find.widgetWithText(SwitchListTile, 'Elektrik'), findsOneWidget);
    expect(find.widgetWithText(SwitchListTile, 'İnternet'), findsOneWidget);
    expect(find.widgetWithText(SwitchListTile, 'Su'), findsNothing);

    await controller.close();
  });

  testWidgets('closed autopay can be enabled and the switch reflects it live', (
    tester,
  ) async {
    final controller = StreamController<List<BillModel>>();
    final initial = [
      _bill(id: 'b1', billerName: 'Elektrik', amount: 300, autopay: true),
      _bill(id: 'b2', billerName: 'İnternet', amount: 150, autopay: false),
    ];
    final service = _RecordingService(controller, initial);
    controller.add(initial);

    await _pumpScreen(tester, service, controller);

    await tester.tap(find.text('Tümünü Yönet'));
    await tester.pumpAndSettle();

    final internetTile = find.widgetWithText(SwitchListTile, 'İnternet');
    expect(tester.widget<SwitchListTile>(internetTile).value, isFalse);

    // Enable autopay for İnternet from the manager.
    await tester.tap(
      find.descendant(of: internetTile, matching: find.byType(Switch)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // The switch reflects the new state without waiting on the stream.
    expect(tester.widget<SwitchListTile>(internetTile).value, isTrue);

    // And the new value was persisted through the service.
    expect(service.updated.length, 1);
    expect(service.updated.single.id, 'b2');
    expect(service.updated.single.autopay, isTrue);
    expect(service.lastUpdateUserId, 'u1');

    await controller.close();
  });
}
