// Widget tests for the Accounts settings screen.
//
// The provider (accountsProvider) is overridden with an in-memory stream and
// accountRepositoryProvider with a recording fake, so no Firebase backend is
// involved. They cover: empty state, populated state, load-error state with
// retry, add form validation + persistence, edit persistence, delete
// confirmation, and the save-error snackbar path.

import 'dart:async';

import 'package:billflow/features/settings/screens/accounts_screen.dart';
import 'package:billflow/shared/models/account_model.dart';
import 'package:billflow/shared/providers/providers.dart';
import 'package:billflow/shared/repositories/account_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final class _FakeAccountRepository implements AccountRepository {
  _FakeAccountRepository(this._controller, List<AccountModel> initial)
    : _items = List.of(initial);

  final StreamController<List<AccountModel>> _controller;
  final List<AccountModel> _items;

  List<AccountModel> get items => List.unmodifiable(_items);

  final List<AccountModel> added = [];
  final List<AccountModel> updated = [];
  final List<String> deleted = [];
  bool failNextWrite = false;

  @override
  Stream<List<AccountModel>> watchAccounts(String userId) => _controller.stream;

  @override
  Future<void> addAccount(String userId, AccountModel account) async {
    _maybeFail();
    final withId = account.copyWith(id: 'a${_items.length + 1}');
    added.add(withId);
    _items.add(withId);
    _controller.add(List.of(_items));
  }

  @override
  Future<void> updateAccount(String userId, AccountModel account) async {
    _maybeFail();
    updated.add(account);
    final index = _items.indexWhere((a) => a.id == account.id);
    if (index >= 0) _items[index] = account;
    _controller.add(List.of(_items));
  }

  @override
  Future<void> deleteAccount(String userId, String accountId) async {
    _maybeFail();
    deleted.add(accountId);
    _items.removeWhere((a) => a.id == accountId);
    _controller.add(List.of(_items));
  }

  void _maybeFail() {
    if (failNextWrite) {
      failNextWrite = false;
      throw Exception('simulated write failure');
    }
  }
}

AccountModel _account({
  String id = 'a1',
  String name = 'Vadesiz',
  String bank = 'Garanti BBVA',
  double balance = 1234.5,
  bool isConnected = true,
  String type = 'checking',
}) {
  return AccountModel(
    id: id,
    userId: 'u1',
    name: name,
    bank: bank,
    balance: balance,
    isConnected: isConnected,
    type: type,
    createdAt: DateTime.utc(2026, 8, 1),
  );
}

Widget _scope(
  _FakeAccountRepository repo,
  StreamController<List<AccountModel>> controller,
) {
  return ProviderScope(
    overrides: [
      currentUidProvider.overrideWithValue('u1'),
      accountRepositoryProvider.overrideWithValue(repo),
      accountsProvider.overrideWith((ref) => controller.stream),
    ],
    child: const MaterialApp(home: Scaffold(body: AccountsScreen())),
  );
}

Future<void> _pump(
  WidgetTester tester,
  _FakeAccountRepository repo,
  StreamController<List<AccountModel>> controller,
) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_scope(repo, controller));
  // Broadcast controllers drop events added before a listener subscribes, so
  // emit the initial payload only after the provider has started listening.
  controller.add(repo.items);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the empty state when there are no accounts', (
    tester,
  ) async {
    final controller = StreamController<List<AccountModel>>.broadcast();
    final repo = _FakeAccountRepository(controller, []);

    await _pump(tester, repo, controller);

    expect(
      find.text(
        'Henüz bağlı hesap yok. "Hesap Ekle" ile ilk banka hesabınızı ekleyin.',
      ),
      findsOneWidget,
    );
    expect(find.text('Hesap Ekle'), findsOneWidget);
    await controller.close();
  });

  testWidgets('renders each account row with name, bank and balance', (
    tester,
  ) async {
    final controller = StreamController<List<AccountModel>>.broadcast();
    final repo = _FakeAccountRepository(controller, [
      _account(),
      _account(
        id: 'a2',
        name: 'Birikim',
        bank: 'Akbank',
        balance: -250.0,
        isConnected: false,
        type: 'savings',
      ),
    ]);

    await _pump(tester, repo, controller);

    expect(find.text('Vadesiz'), findsOneWidget);
    expect(find.text('Garanti BBVA'), findsOneWidget);
    expect(find.text('₺1234.50'), findsOneWidget);
    expect(find.text('Birikim'), findsOneWidget);
    expect(find.text('Bağlı'), findsOneWidget);
    expect(find.text('Bağlı Değil'), findsOneWidget);
    await controller.close();
  });

  testWidgets('shows the error state and retry re-subscribes', (tester) async {
    final controller = StreamController<List<AccountModel>>.broadcast();
    final repo = _FakeAccountRepository(controller, []);

    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_scope(repo, controller));
    controller.addError(Exception('boom'));
    await tester.pumpAndSettle();

    expect(find.text('Hesaplar yüklenirken bir sorun oluştu.'), findsOneWidget);
    expect(find.text('Yeniden Dene'), findsOneWidget);

    controller.add(const []);
    await tester.tap(find.text('Yeniden Dene'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Henüz bağlı hesap yok. "Hesap Ekle" ile ilk banka hesabınızı ekleyin.',
      ),
      findsOneWidget,
    );
    await controller.close();
  });

  testWidgets('add form validates required fields and persists the account', (
    tester,
  ) async {
    final controller = StreamController<List<AccountModel>>.broadcast();
    final repo = _FakeAccountRepository(controller, []);

    await _pump(tester, repo, controller);

    await tester.tap(find.text('Hesap Ekle'));
    await tester.pumpAndSettle();
    expect(
      find.text('Hesap Ekle'),
      findsNWidgets(2),
    ); // header button + dialog title

    // Empty submit surfaces validation errors.
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(find.text('Hesap adı zorunludur'), findsOneWidget);
    expect(find.text('Banka adı zorunludur'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Hesap Adı'),
      'Ortak Hesap',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Banka'),
      'İş Bankası',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Bakiye (₺)'),
      '2.500,50',
    );

    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(repo.added.length, 1);
    final added = repo.added.single;
    expect(added.name, 'Ortak Hesap');
    expect(added.bank, 'İş Bankası');
    expect(added.balance, 2500.50);
    expect(added.userId, 'u1');
    expect(added.isConnected, isTrue);
    // The stream re-emits the added account so the row shows up.
    expect(find.text('Ortak Hesap'), findsOneWidget);
    await controller.close();
  });

  testWidgets('edit dialog is prefilled and persists the change', (
    tester,
  ) async {
    final controller = StreamController<List<AccountModel>>.broadcast();
    final repo = _FakeAccountRepository(controller, [_account()]);

    await _pump(tester, repo, controller);

    await tester.tap(find.byTooltip('Düzenle'));
    await tester.pumpAndSettle();
    expect(find.text('Hesabı Düzenle'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Hesap Adı'),
      'Ana Hesap',
    );
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(repo.updated.length, 1);
    expect(repo.updated.single.id, 'a1');
    expect(repo.updated.single.name, 'Ana Hesap');
    expect(find.text('Ana Hesap'), findsOneWidget);
    await controller.close();
  });

  testWidgets('delete asks for confirmation and only deletes on confirm', (
    tester,
  ) async {
    final controller = StreamController<List<AccountModel>>.broadcast();
    final repo = _FakeAccountRepository(controller, [_account()]);

    await _pump(tester, repo, controller);

    await tester.tap(find.byTooltip('Sil'));
    await tester.pumpAndSettle();
    expect(find.text('Hesabı Sil'), findsOneWidget);

    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(repo.deleted, isEmpty);

    await tester.tap(find.byTooltip('Sil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sil'));
    await tester.pumpAndSettle();

    expect(repo.deleted, ['a1']);
    expect(find.text('Vadesiz'), findsNothing);
    await controller.close();
  });

  testWidgets('a failed save keeps the dialog open and shows a snackbar', (
    tester,
  ) async {
    final controller = StreamController<List<AccountModel>>.broadcast();
    final repo = _FakeAccountRepository(controller, []);

    await _pump(tester, repo, controller);

    await tester.tap(find.text('Hesap Ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Hesap Adı'),
      'Hesap',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Banka'),
      'Banka',
    );

    repo.failNextWrite = true;
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(
      find.text('Hesap kaydedilemedi. Lütfen tekrar deneyin.'),
      findsOneWidget,
    );
    expect(find.text('Hesap Ekle'), findsNWidgets(2)); // dialog still open
    expect(repo.added, isEmpty);
    await tester.pump(const Duration(seconds: 5));
    await controller.close();
  });
}
