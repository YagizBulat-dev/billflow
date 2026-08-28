// ignore_for_file: depend_on_referenced_packages
//
// Focused widget tests for the Subscriptions section:
//   (1) turning an active subscription off asks for confirmation and only
//       persists on confirm (decline/dismiss leaves state unchanged),
//   (2) re-activating a cancelled subscription is direct (no dialog),
//   (3) the savings-suggestion actions are wired (never dead buttons),
//   (4) the add-subscription form validates and persists a new subscription.
//
// Data providers are overridden with in-memory streams and a recording
// FirestoreService fake; no Firebase backend is involved. A fake
// FirebasePlatform lets the fake service subclass build (FirebaseFirestore
// is never actually queried).

import 'dart:async';

import 'package:billflow/features/subscriptions/screens/subscriptions_screen.dart';
import 'package:billflow/features/subscriptions/widgets/add_subscription_form.dart';
import 'package:billflow/features/subscriptions/widgets/subscription_detail_panel.dart';
import 'package:billflow/shared/models/models.dart';
import 'package:billflow/shared/providers/providers.dart';
import 'package:billflow/shared/services/firestore_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Lets [Firebase.app()] succeed so [FirestoreService] (whose `_db` field is
/// only ever touched by the overridden methods) can be constructed.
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

/// FirestoreService fake that records subscription writes and replays the
/// resulting list through the subscriptions stream (simulating the Firestore
/// snapshot behavior the UI relies on).
final class _RecordingService extends FirestoreService {
  _RecordingService(this._controller, this._current);

  final StreamController<List<SubscriptionModel>> _controller;
  final List<SubscriptionModel> _current;

  final List<SubscriptionModel> updated = [];
  final List<SubscriptionModel> added = [];
  String? lastUpdateUserId;
  String? lastAddUserId;

  @override
  Future<void> updateSubscription(String userId, SubscriptionModel sub) async {
    lastUpdateUserId = userId;
    updated.add(sub);
    final index = _current.indexWhere((s) => s.id == sub.id);
    if (index >= 0) _current[index] = sub;
    _controller.add(List.of(_current));
  }

  @override
  Future<void> addSubscription(String userId, SubscriptionModel sub) async {
    lastAddUserId = userId;
    added.add(sub);
    _current.add(sub);
    _controller.add(List.of(_current));
  }
}

SubscriptionModel _sub({
  String id = 's1',
  String serviceName = 'Netflix',
  double amount = 199.99,
  String billingCycle = 'monthly',
  String category = 'Eğlence',
  bool isActive = true,
}) {
  return SubscriptionModel(
    id: id,
    userId: 'u1',
    billId: '',
    serviceName: serviceName,
    category: category,
    amount: amount,
    billingCycle: billingCycle,
    isActive: isActive,
    nextBillingDate: DateTime.now().add(const Duration(days: 14)),
    priceHistory: const [179.99, 189.99, 199.99],
    createdAt: DateTime.now().subtract(const Duration(days: 180)),
  );
}

Widget _scope(
  _RecordingService service,
  StreamController<List<SubscriptionModel>> controller,
) {
  return ProviderScope(
    overrides: [
      currentUserProvider.overrideWith((ref) => Stream.value(null)),
      subscriptionsProvider.overrideWith((ref) => controller.stream),
      firestoreServiceProvider.overrideWith((ref) => service),
    ],
    child: const MaterialApp(home: Scaffold(body: SubscriptionsScreen())),
  );
}

/// Enlarges the test surface so the 4-column subscription grid (and the grid
/// next to the open 360px detail panel) renders without card overflow, then
/// pumps the screen.
Future<void> _pumpScreen(
  WidgetTester tester,
  _RecordingService service,
  StreamController<List<SubscriptionModel>> controller,
) async {
  tester.view.physicalSize = const Size(2000, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_scope(service, controller));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    Firebase.delegatePackingProperty = _FakeFirebasePlatform();
    // The screen and add form render dates with the 'tr' locale (e.g.
    // 'd MMMM yyyy'); main() normally initializes it, tests must too.
    initializeDateFormatting('tr');
  });

  testWidgets(
    'turning an active subscription off asks for confirmation; decline '
    'changes neither state nor persistence',
    (tester) async {
      final controller = StreamController<List<SubscriptionModel>>();
      final initial = [_sub()];
      final service = _RecordingService(controller, initial);
      controller.add(initial);

      await _pumpScreen(tester, service, controller);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      // The confirmation dialog appears with the natural Turkish equivalent
      // of "Are you sure you want to cancel this subscription?".
      expect(
        find.text('Netflix aboneliğini iptal etmek istediğinize emin misiniz?'),
        findsOneWidget,
      );

      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();

      expect(
        service.updated,
        isEmpty,
        reason: 'declining must not persist anything',
      );
      expect(
        tester.widget<Switch>(find.byType(Switch)).value,
        isTrue,
        reason: 'visible state must stay unchanged',
      );
      await controller.close();
    },
  );

  testWidgets(
    'confirming the dialog cancels the subscription through the service',
    (tester) async {
      final controller = StreamController<List<SubscriptionModel>>();
      final initial = [_sub()];
      final service = _RecordingService(controller, initial);
      controller.add(initial);

      await _pumpScreen(tester, service, controller);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Evet, İptal Et'));
      await tester.pumpAndSettle();

      expect(service.updated.length, 1);
      expect(service.updated.single.id, 's1');
      expect(service.updated.single.isActive, isFalse);
      // The snapshot stream now carries the inactive state; the card stays in
      // the grid and its switch reflects the persisted value.
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      await controller.close();
    },
  );

  testWidgets('dismissing the dialog keeps the subscription active', (
    tester,
  ) async {
    final controller = StreamController<List<SubscriptionModel>>();
    final initial = [_sub()];
    final service = _RecordingService(controller, initial);
    controller.add(initial);

    await _pumpScreen(tester, service, controller);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    // Close via the barrier instead of a button.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(service.updated, isEmpty);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    await controller.close();
  });

  testWidgets('re-activating a cancelled subscription is direct (no dialog)', (
    tester,
  ) async {
    final controller = StreamController<List<SubscriptionModel>>();
    final initial = [_sub(isActive: false, serviceName: 'Strava')];
    final service = _RecordingService(controller, initial);
    controller.add(initial);

    await _pumpScreen(tester, service, controller);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(service.updated.length, 1);
    expect(service.updated.single.id, 's1');
    expect(service.updated.single.isActive, isTrue);
    await controller.close();
  });

  testWidgets('tapping a subscription card opens its detail panel', (
    tester,
  ) async {
    final controller = StreamController<List<SubscriptionModel>>();
    final initial = [_sub()];
    final service = _RecordingService(controller, initial);
    controller.add(initial);

    await _pumpScreen(tester, service, controller);

    await tester.tap(find.text('Netflix'));
    await tester.pumpAndSettle();

    expect(find.text('Abonelik Detayı'), findsOneWidget);
    expect(find.text('Aboneliği İptal Et'), findsOneWidget);
    await controller.close();
  });

  testWidgets('detail panel cancel button reuses the confirmation + persist '
      'path', (tester) async {
    final controller = StreamController<List<SubscriptionModel>>();
    final initial = [_sub()];
    final service = _RecordingService(controller, initial);
    controller.add(initial);

    await _pumpScreen(tester, service, controller);

    await tester.tap(find.text('Netflix'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aboneliği İptal Et'));
    await tester.pumpAndSettle();

    expect(
      find.text('Netflix aboneliğini iptal etmek istediğinize emin misiniz?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Evet, İptal Et'));
    await tester.pumpAndSettle();

    expect(service.updated.length, 1);
    expect(service.updated.single.isActive, isFalse);
    // Panel stays open and now offers re-activation for the inactive state.
    expect(find.text('Yeniden Aktifleştir'), findsOneWidget);
    await controller.close();
  });

  testWidgets('savings suggestion actions are wired, not dead buttons', (
    tester,
  ) async {
    final controller = StreamController<List<SubscriptionModel>>();
    final initial = [
      _sub(id: 's1', serviceName: 'Netflix', amount: 199.99),
      _sub(id: 's2', serviceName: 'Spotify', amount: 59.99),
      _sub(id: 's3', serviceName: 'iCloud', amount: 64.99, category: 'Yazılım'),
      _sub(id: 's4', serviceName: 'Adobe', amount: 849.0, category: 'Yazılım'),
    ];
    final service = _RecordingService(controller, initial);
    controller.add(initial);

    await _pumpScreen(tester, service, controller);

    // 4 active subs: both "İncele" and "Harekete Geç" cards are shown.
    expect(find.text('İncele'), findsOneWidget);
    expect(find.text('Harekete Geç'), findsOneWidget);

    // "Harekete Geç" opens the detail of the most expensive subscription.
    await tester.tap(find.text('Harekete Geç'));
    await tester.pumpAndSettle();
    expect(find.text('Abonelik Detayı'), findsOneWidget);
    // 'Adobe' appears in its grid card and in the detail panel.
    expect(
      find.descendant(
        of: find.byType(SubscriptionDetailPanel),
        matching: find.text('Adobe'),
      ),
      findsOneWidget,
    );
    await controller.close();
  });

  testWidgets('empty-state savings action opens the add subscription form', (
    tester,
  ) async {
    final controller = StreamController<List<SubscriptionModel>>();
    final service = _RecordingService(controller, []);
    controller.add(const []);

    await _pumpScreen(tester, service, controller);

    expect(find.text('Başla'), findsOneWidget);
    await tester.tap(find.text('Başla'));
    await tester.pumpAndSettle();

    expect(find.text('Yeni Abonelik Ekle'), findsOneWidget);
    await controller.close();
  });

  testWidgets('add subscription form validates and persists a subscription', (
    tester,
  ) async {
    final controller = StreamController<List<SubscriptionModel>>.broadcast();
    final service = _RecordingService(controller, []);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [firestoreServiceProvider.overrideWith((ref) => service)],
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: AddSubscriptionForm(userId: 'u1', onClose: () {}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Empty submission surfaces validation errors for required fields.
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(find.text('Hizmet adı gerekli'), findsOneWidget);
    expect(find.text('Tutar gerekli'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Hizmet Adı'),
      'Disney+',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tutar (₺)'),
      '149.99',
    );

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Yazılım').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('Kaydet'));
    // Advance the success snackbar without waiting on unrelated animations.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(service.added.length, 1);
    final added = service.added.single;
    expect(added.serviceName, 'Disney+');
    expect(added.category, 'Yazılım');
    expect(added.amount, 149.99);
    expect(added.billingCycle, 'monthly');
    expect(added.isActive, isTrue);
    expect(added.nextBillingDate.isAfter(DateTime.now()), isTrue);
    await controller.close();
  });

  testWidgets(
    'monthly total sums every subscription, normalizing yearly plans to '
    'their monthly share (header, pie legend, savings)',
    (tester) async {
      final controller = StreamController<List<SubscriptionModel>>();
      final initial = [
        _sub(
          id: 's1',
          serviceName: 'Netflix',
          amount: 100,
          category: 'Eğlence',
        ),
        _sub(id: 's2', serviceName: 'Spotify', amount: 50, category: 'Eğlence'),
        // 1200/yr must count as 100/mo, not as 1200.
        _sub(
          id: 's3',
          serviceName: 'Adobe',
          amount: 1200,
          billingCycle: 'yearly',
          category: 'Yazılım',
        ),
      ];
      final service = _RecordingService(controller, initial);
      controller.add(initial);

      await _pumpScreen(tester, service, controller);

      // Header total: 100 + 50 + 1200/12 = 250.
      expect(
        find.text('3 aktif abonelik · Aylık toplam ₺250,00'),
        findsOneWidget,
      );
      // Summary pie center shows the same normalized total.
      expect(find.text('₺250,00'), findsOneWidget);
      // Category legend: Eğlence 150 (60%), Yazılım 100 (40%).
      expect(find.text('₺150,00'), findsOneWidget);
      expect(find.text('₺100,00'), findsWidgets);
      expect(find.text('%60 pay'), findsOneWidget);
      expect(find.text('%40 pay'), findsOneWidget);
      // Savings text totals only monthly plans: 100 + 50 = 150.
      expect(
        find.textContaining('Tüm aylık aboneliklerinizi toplam ₺150,00'),
        findsOneWidget,
      );
      await controller.close();
    },
  );

  testWidgets('narrow-viewport grid renders without RenderFlex overflow', (
    tester,
  ) async {
    final controller = StreamController<List<SubscriptionModel>>();
    // Enough cards that the grid reflows to a second row.
    final initial = [
      _sub(id: 's1', serviceName: 'Netflix', amount: 199.99),
      _sub(id: 's2', serviceName: 'Spotify', amount: 59.99),
      _sub(id: 's3', serviceName: 'iCloud', amount: 64.99),
      _sub(id: 's4', serviceName: 'Adobe', amount: 849.0),
      _sub(id: 's5', serviceName: 'Disney+', amount: 149.99),
    ];
    final service = _RecordingService(controller, initial);
    controller.add(initial);

    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_scope(service, controller));
    await tester.pumpAndSettle();

    // 5 cards reflow into a 3-column grid (two rows); the cards must fit
    // their cells without overflowing.
    expect(tester.takeException(), isNull);
    expect(find.text('Disney+'), findsOneWidget);
    await controller.close();
  });
}
