import 'dart:async';

import 'package:billflow/features/settings/screens/accounts_screen.dart';
import 'package:billflow/features/settings/screens/integrations_screen.dart';
import 'package:billflow/shared/models/account_model.dart';
import 'package:billflow/shared/models/integration_model.dart';
import 'package:billflow/shared/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AccountsScreen does not overflow on a 400px phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final controller = StreamController<List<AccountModel>>.broadcast();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUidProvider.overrideWithValue('u1'),
          accountsProvider.overrideWith((ref) => controller.stream),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AccountsScreen()),
        ),
      ),
    );
    controller.add(const []);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull,
        reason: 'AccountsScreen empty should not overflow on phone');
    await controller.close();
  });

  testWidgets('AccountsScreen populated row does not overflow on 400px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final controller = StreamController<List<AccountModel>>.broadcast();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUidProvider.overrideWithValue('u1'),
          accountsProvider.overrideWith((ref) => controller.stream),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AccountsScreen()),
        ),
      ),
    );
    controller.add([
      AccountModel(
        id: 'a1',
        userId: 'u1',
        name: 'Vadesiz',
        bank: 'Garanti BBVA',
        balance: 1234.5,
        isConnected: true,
        type: 'checking',
        createdAt: DateTime.utc(2026, 8, 1),
      ),
    ]);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull,
        reason: 'AccountsScreen populated row should not overflow on phone');
    await controller.close();
  });

  testWidgets('IntegrationsScreen does not overflow on a 400px phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final controller = StreamController<List<IntegrationModel>>.broadcast();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUidProvider.overrideWithValue('u1'),
          integrationsProvider.overrideWith((ref) => controller.stream),
        ],
        child: const MaterialApp(
          home: Scaffold(body: IntegrationsScreen()),
        ),
      ),
    );
    controller.add(const []);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull,
        reason: 'IntegrationsScreen should not overflow on phone');
    await controller.close();
  });
}
