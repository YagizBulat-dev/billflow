// Unit tests for AccountModel parsing/nullability. They exercise the
// Firestore-facing `fromMap` factory directly so no Firebase platform is
// needed, and confirm that legacy/missing/unexpected field types degrade to
// safe defaults instead of throwing.

import 'package:billflow/shared/models/account_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AccountModel.fromMap', () {
    test('parses a complete document', () {
      final now = DateTime.utc(2026, 8, 1);
      final model = AccountModel.fromMap({
        'userId': 'u1',
        'name': 'Vadesiz',
        'bank': 'Garanti BBVA',
        'balance': 1234.5,
        'isConnected': true,
        'type': 'checking',
        'lastSyncAt': Timestamp.fromDate(now),
        'createdAt': Timestamp.fromDate(now),
      }, id: 'a1');

      expect(model.id, 'a1');
      expect(model.userId, 'u1');
      expect(model.name, 'Vadesiz');
      expect(model.bank, 'Garanti BBVA');
      expect(model.balance, 1234.5);
      expect(model.isConnected, isTrue);
      expect(model.type, 'checking');
      expect(model.lastSyncAt!.isAtSameMomentAs(now), isTrue);
      expect(model.createdAt.isAtSameMomentAs(now), isTrue);
    });

    test('defaults when required fields are missing', () {
      final model = AccountModel.fromMap({}, id: 'a1');

      expect(model.id, 'a1');
      expect(model.userId, '');
      expect(model.name, '');
      expect(model.bank, '');
      expect(model.balance, 0);
      expect(model.isConnected, isTrue);
      expect(model.type, 'checking');
      expect(model.lastSyncAt, isNull);
      expect(model.createdAt.isAfter(DateTime(2000)), isTrue);
    });

    test('tolerates int balances and unexpected field types', () {
      final model = AccountModel.fromMap({
        'balance': 1500, // Firestore stores whole numbers as int
        'isConnected': 'yes', // unexpected type -> default true
        'type': 42, // unexpected type -> default checking
      });

      expect(model.balance, 1500.0);
      expect(model.isConnected, isTrue);
      expect(model.type, 'checking');
    });

    test('treats null timestamps as absent', () {
      final now = DateTime.utc(2026, 8, 1);
      final model = AccountModel.fromMap({
        'lastSyncAt': null,
        'createdAt': Timestamp.fromDate(now),
      });

      expect(model.lastSyncAt, isNull);
      expect(model.createdAt.isAtSameMomentAs(now), isTrue);
    });

    test('toMap round-trips through fromMap', () {
      final now = DateTime.utc(2026, 8, 1);
      final original = AccountModel(
        id: 'a1',
        userId: 'u1',
        name: 'Birikim',
        bank: 'Akbank',
        balance: -50.25,
        isConnected: false,
        type: 'savings',
        lastSyncAt: now,
        createdAt: now,
      );

      final parsed = AccountModel.fromMap(original.toMap(), id: 'a1');
      expect(parsed.name, original.name);
      expect(parsed.bank, original.bank);
      expect(parsed.balance, original.balance);
      expect(parsed.isConnected, original.isConnected);
      expect(parsed.type, original.type);
      expect(parsed.lastSyncAt!.isAtSameMomentAs(original.lastSyncAt!), isTrue);
      expect(parsed.createdAt.isAtSameMomentAs(original.createdAt), isTrue);
    });
  });
}
