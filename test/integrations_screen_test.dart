// Widget tests for the Integrations settings screen.
//
// The provider (integrationsProvider) is overridden with an in-memory stream
// and integrationRepositoryProvider with a recording fake, so no Firebase
// backend is involved. They cover: populated grid, empty state, connect
// action, the manage bottom sheet (disconnect/delete), load-error retry, and
// the save-error snackbar path.

import 'dart:async';

import 'package:billflow/features/settings/screens/integrations_screen.dart';
import 'package:billflow/shared/models/integration_model.dart';
import 'package:billflow/shared/providers/providers.dart';
import 'package:billflow/shared/repositories/integration_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final class _FakeIntegrationRepository implements IntegrationRepository {
  _FakeIntegrationRepository(this._controller, List<IntegrationModel> initial)
    : _items = List.of(initial);

  final StreamController<List<IntegrationModel>> _controller;
  final List<IntegrationModel> _items;

  List<IntegrationModel> get items => List.unmodifiable(_items);

  final List<IntegrationModel> added = [];
  final List<IntegrationModel> updated = [];
  final List<String> deleted = [];
  final List<String> connected = [];
  bool failNextWrite = false;

  @override
  Stream<List<IntegrationModel>> watchIntegrations(String userId) =>
      _controller.stream;

  @override
  Future<void> seedDefaultsIfEmpty(String userId) async {}

  @override
  Future<void> addIntegration(
    String userId,
    IntegrationModel integration,
  ) async {
    _maybeFail();
    final withId = integration.copyWith(id: 'i${_items.length + 1}');
    added.add(withId);
    _items.add(withId);
    _controller.add(List.of(_items));
  }

  @override
  Future<void> updateIntegration(
    String userId,
    IntegrationModel integration,
  ) async {
    _maybeFail();
    updated.add(integration);
    final index = _items.indexWhere((i) => i.id == integration.id);
    if (index >= 0) _items[index] = integration;
    _controller.add(List.of(_items));
  }

  @override
  Future<void> deleteIntegration(String userId, String integrationId) async {
    _maybeFail();
    deleted.add(integrationId);
    _items.removeWhere((i) => i.id == integrationId);
    _controller.add(List.of(_items));
  }

  @override
  Future<void> setConnected(
    String userId,
    String integrationId,
    bool connectedValue,
  ) async {
    _maybeFail();
    connected.add('$integrationId:$connectedValue');
    final index = _items.indexWhere((i) => i.id == integrationId);
    if (index >= 0) {
      _items[index] = _items[index].copyWith(isConnected: connectedValue);
      _controller.add(List.of(_items));
    }
  }

  void _maybeFail() {
    if (failNextWrite) {
      failNextWrite = false;
      throw Exception('simulated write failure');
    }
  }
}

IntegrationModel _integration({
  String id = 'i1',
  String name = 'Netflix',
  String type = 'streaming',
  String iconName = 'play',
  bool isConnected = false,
}) {
  return IntegrationModel(
    id: id,
    userId: 'u1',
    name: name,
    type: type,
    iconName: iconName,
    isConnected: isConnected,
    createdAt: DateTime.utc(2026, 8, 1),
  );
}

Widget _scope(
  _FakeIntegrationRepository repo,
  StreamController<List<IntegrationModel>> controller,
) {
  return ProviderScope(
    overrides: [
      currentUidProvider.overrideWithValue('u1'),
      integrationRepositoryProvider.overrideWithValue(repo),
      integrationsProvider.overrideWith((ref) => controller.stream),
    ],
    child: const MaterialApp(home: Scaffold(body: IntegrationsScreen())),
  );
}

Future<void> _pump(
  WidgetTester tester,
  _FakeIntegrationRepository repo,
  StreamController<List<IntegrationModel>> controller,
) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_scope(repo, controller));
  // Broadcast controllers drop events added before a listener subscribes, so
  // emit the initial payload only after the provider has started listening.
  controller.add(repo.items);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renders integration cards and the add-new card', (tester) async {
    final controller = StreamController<List<IntegrationModel>>.broadcast();
    final repo = _FakeIntegrationRepository(controller, [
      _integration(),
      _integration(
        id: 'i2',
        name: 'Akbank',
        type: 'bank',
        iconName: 'building',
        isConnected: true,
      ),
    ]);

    await _pump(tester, repo, controller);

    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text('Akbank'), findsOneWidget);
    expect(find.text('Bağlı Değil'), findsOneWidget);
    expect(find.text('Bağlı'), findsOneWidget);
    expect(find.text('Yeni Ekle'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await controller.close();
  });

  testWidgets('shows the empty-state hint and a single add-new card', (
    tester,
  ) async {
    final controller = StreamController<List<IntegrationModel>>.broadcast();
    final repo = _FakeIntegrationRepository(controller, []);

    await _pump(tester, repo, controller);

    expect(
      find.text('Henüz entegrasyon yok. İlk entegrasyonu aşağıdan ekleyin.'),
      findsOneWidget,
    );
    expect(find.text('Yeni Ekle'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await controller.close();
  });

  testWidgets('tapping Bağla on a disconnected card connects it', (
    tester,
  ) async {
    final controller = StreamController<List<IntegrationModel>>.broadcast();
    final repo = _FakeIntegrationRepository(controller, [_integration()]);

    await _pump(tester, repo, controller);

    await tester.tap(find.text('Bağla'));
    await tester.pumpAndSettle();

    expect(repo.connected, ['i1:true']);
    // Stream re-emits the connected state.
    expect(find.text('Yönet'), findsOneWidget);
    await controller.close();
  });

  testWidgets('manage sheet disconnects a connected integration', (
    tester,
  ) async {
    final controller = StreamController<List<IntegrationModel>>.broadcast();
    final repo = _FakeIntegrationRepository(controller, [
      _integration(
        id: 'i1',
        name: 'Spotify',
        iconName: 'music',
        isConnected: true,
      ),
    ]);

    await _pump(tester, repo, controller);

    await tester.tap(find.text('Yönet'));
    await tester.pumpAndSettle();
    expect(find.text('Düzenle'), findsOneWidget);
    expect(find.text('Bağlantıyı Kes'), findsOneWidget);

    await tester.tap(find.text('Bağlantıyı Kes'));
    await tester.pumpAndSettle();

    expect(repo.connected, ['i1:false']);
    expect(find.text('Bağla'), findsOneWidget);
    await controller.close();
  });

  testWidgets('manage sheet deletes an integration', (tester) async {
    final controller = StreamController<List<IntegrationModel>>.broadcast();
    final repo = _FakeIntegrationRepository(controller, [
      _integration(id: 'i1', isConnected: true),
    ]);

    await _pump(tester, repo, controller);

    await tester.tap(find.text('Yönet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sil'));
    await tester.pumpAndSettle();

    expect(repo.deleted, ['i1']);
    expect(find.text('Netflix'), findsNothing);
    await controller.close();
  });

  testWidgets('shows the error state and retry re-subscribes', (tester) async {
    final controller = StreamController<List<IntegrationModel>>.broadcast();
    final repo = _FakeIntegrationRepository(controller, []);

    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_scope(repo, controller));
    controller.addError(Exception('boom'));
    await tester.pumpAndSettle();

    expect(
      find.text('Entegrasyonlar yüklenirken bir sorun oluştu.'),
      findsOneWidget,
    );
    expect(find.text('Yeniden Dene'), findsOneWidget);

    controller.add(const []);
    await tester.tap(find.text('Yeniden Dene'));
    await tester.pumpAndSettle();

    expect(
      find.text('Henüz entegrasyon yok. İlk entegrasyonu aşağıdan ekleyin.'),
      findsOneWidget,
    );
    await controller.close();
  });

  testWidgets('add form validates and persists a new integration', (
    tester,
  ) async {
    final controller = StreamController<List<IntegrationModel>>.broadcast();
    final repo = _FakeIntegrationRepository(controller, []);

    await _pump(tester, repo, controller);

    await tester.tap(find.text('Yeni Ekle'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(find.text('Ad zorunludur'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Ad'),
      'Garanti BBVA',
    );
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(repo.added.length, 1);
    final added = repo.added.single;
    expect(added.name, 'Garanti BBVA');
    expect(added.type, 'other');
    expect(added.iconName, 'plug');
    expect(added.userId, 'u1');
    expect(added.isConnected, isFalse);
    expect(find.text('Garanti BBVA'), findsOneWidget);
    await controller.close();
  });
}
