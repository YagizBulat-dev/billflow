// Unit tests for IntegrationModel parsing/nullability. They exercise the
// Firestore-facing `fromMap` factory directly so no Firebase platform is
// needed, and confirm that legacy/missing/unexpected field types degrade to
// safe defaults instead of throwing.

import 'package:billflow/shared/models/integration_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('IntegrationModel.fromMap', () {
    test('parses a complete document', () {
      final now = DateTime.utc(2026, 8, 1);
      final model = IntegrationModel.fromMap({
        'userId': 'u1',
        'name': 'Netflix',
        'type': 'streaming',
        'iconName': 'play',
        'isConnected': true,
        'config': {'apiKey': 'abc'},
        'connectedAt': Timestamp.fromDate(now),
        'createdAt': Timestamp.fromDate(now),
      }, id: 'i1');

      expect(model.id, 'i1');
      expect(model.userId, 'u1');
      expect(model.name, 'Netflix');
      expect(model.type, 'streaming');
      expect(model.iconName, 'play');
      expect(model.isConnected, isTrue);
      expect(model.config, {'apiKey': 'abc'});
      expect(model.connectedAt!.isAtSameMomentAs(now), isTrue);
      expect(model.createdAt.isAtSameMomentAs(now), isTrue);
    });

    test('defaults when required fields are missing', () {
      final model = IntegrationModel.fromMap({}, id: 'i1');

      expect(model.id, 'i1');
      expect(model.userId, '');
      expect(model.name, '');
      expect(model.type, 'other');
      expect(model.iconName, 'plug');
      expect(model.isConnected, isFalse);
      expect(model.config, isEmpty);
      expect(model.connectedAt, isNull);
      expect(model.createdAt.isAfter(DateTime(2000)), isTrue);
    });

    test('tolerates unexpected field types', () {
      final model = IntegrationModel.fromMap({
        'type': 7, // unexpected type -> default other
        'iconName': 7, // unexpected type -> default plug
        'isConnected': 'yes', // unexpected type -> default false
        'config': 'not-a-map', // unexpected type -> empty map
      });

      expect(model.type, 'other');
      expect(model.iconName, 'plug');
      expect(model.isConnected, isFalse);
      expect(model.config, isEmpty);
    });

    test('treats null timestamps as absent', () {
      final now = DateTime.utc(2026, 8, 1);
      final model = IntegrationModel.fromMap({
        'connectedAt': null,
        'createdAt': Timestamp.fromDate(now),
      });

      expect(model.connectedAt, isNull);
      expect(model.createdAt.isAtSameMomentAs(now), isTrue);
    });

    test('toMap round-trips through fromMap', () {
      final now = DateTime.utc(2026, 8, 1);
      final original = IntegrationModel(
        id: 'i1',
        userId: 'u1',
        name: 'Akbank',
        type: 'bank',
        iconName: 'building',
        isConnected: false,
        config: const {'sandbox': true},
        connectedAt: now,
        createdAt: now,
      );

      final parsed = IntegrationModel.fromMap(original.toMap(), id: 'i1');
      expect(parsed.name, original.name);
      expect(parsed.type, original.type);
      expect(parsed.iconName, original.iconName);
      expect(parsed.isConnected, original.isConnected);
      expect(parsed.config, original.config);
      expect(
        parsed.connectedAt!.isAtSameMomentAs(original.connectedAt!),
        isTrue,
      );
      expect(parsed.createdAt.isAtSameMomentAs(original.createdAt), isTrue);
    });
  });
}
