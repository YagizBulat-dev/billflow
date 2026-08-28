// ignore_for_file: must_be_immutable, subtype_of_sealed_class
//
// Unit tests for the buffered event persistence added in Issue 2.
//
// FirestoreAgentStore.appendEvent no longer issues one network `.set()` per
// event on the harness hot path: it enqueues into an in-memory buffer and
// flushes via a WriteBatch. These tests use a scripted FirebaseFirestore fake
// (no real backend, no method channels) to prove that:
//
//   (a) appendEvent returns without waiting on the backend flush,
//   (b) a flush writes buffered events in order with the exact document
//       paths and field shapes used before buffering,
//   (c) close() drains every pending event and later appends are discarded.

import 'dart:async';

import 'package:agent_harness_core/agent_harness_core.dart';
import 'package:billflow/shared/services/firestore_agent_store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// A write recorded by [_ScriptedBatch.set].
final class _RecordedWrite {
  _RecordedWrite(this.path, this.data);

  final String path;
  final Map<String, dynamic> data;
}

/// Scripted [WriteBatch]: records `set` calls and routes `commit` through the
/// scripted firestore so the test can observe and gate network round-trips.
final class _ScriptedBatch implements WriteBatch {
  _ScriptedBatch(this._firestore);

  final _ScriptedFirestore _firestore;
  final List<_RecordedWrite> writes = [];

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) {
    writes.add(_RecordedWrite(document.path, data as Map<String, dynamic>));
  }

  @override
  Future<void> commit() => _firestore.commitBatch(List.of(writes));

  @override
  void delete(DocumentReference document) {
    throw UnimplementedError('WriteBatch.delete is not used by this test');
  }

  @override
  void update(DocumentReference document, Map<String, dynamic> data) {
    throw UnimplementedError('WriteBatch.update is not used by this test');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnimplementedError(
      'WriteBatch.${invocation.memberName} is not used by this test',
    );
  }
}

final class _ScriptedCollection
    implements CollectionReference<Map<String, dynamic>> {
  _ScriptedCollection(this.path);

  @override
  final String path;

  int _autoId = 0;

  @override
  String get id => path.substring(path.lastIndexOf('/') + 1);

  @override
  DocumentReference<Map<String, dynamic>> doc([String? documentPath]) {
    final childId = documentPath ?? 'auto-${_autoId++}';
    return _ScriptedDocument('$path/$childId');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnimplementedError(
      'CollectionReference.${invocation.memberName} is not used by this test',
    );
  }
}

final class _ScriptedDocument
    implements DocumentReference<Map<String, dynamic>> {
  _ScriptedDocument(this.path);

  @override
  final String path;

  @override
  String get id => path.substring(path.lastIndexOf('/') + 1);

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _ScriptedCollection('$path/$collectionPath');

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnimplementedError(
      'DocumentReference.${invocation.memberName} is not used by this test',
    );
  }
}

/// Scripted [FirebaseFirestore] used only for the event buffering path
/// (`collection`/`doc` ref building and `batch` commits). Any other member
/// (transactions, reads, ...) throws, keeping the test focused.
final class _ScriptedFirestore implements FirebaseFirestore {
  _ScriptedFirestore();

  /// Number of `commit` calls the store has made.
  int commitCalls = 0;

  /// Committed batches, in commit order; each holds writes in append order.
  final List<List<_RecordedWrite>> committedBatches = [];

  /// When non-null, every `commit` blocks until it completes. Lets the test
  /// prove appendEvent does not await the backend.
  Completer<void>? commitGate;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _ScriptedCollection(path);

  @override
  WriteBatch batch() => _ScriptedBatch(this);

  Future<void> commitBatch(List<_RecordedWrite> writes) {
    commitCalls++;
    committedBatches.add(List.of(writes));
    final gate = commitGate;
    return gate == null ? Future<void>.value() : gate.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw UnimplementedError(
      'FirebaseFirestore.${invocation.memberName} is not used by this test',
    );
  }
}

AgentTextDelta _event(String id, int sequence) => AgentTextDelta(
  id: id,
  runId: 'run-1',
  sessionId: 'session-1',
  sequence: sequence,
  occurredAt: DateTime.utc(2026, 1, 1).add(Duration(seconds: sequence)),
  delta: 'delta-$id',
);

String _eventPath(String id) =>
    'users/test/aiSessions/session-1/runs/run-1/events/$id';

FirestoreAgentStore _store(
  _ScriptedFirestore firestore, {
  required int flushThreshold,
}) => FirestoreAgentStore(
  uid: 'test',
  firestore: firestore,
  flushInterval: const Duration(days: 1),
  flushThreshold: flushThreshold,
);

void main() {
  test(
    'appendEvent returns immediately and never blocks on the backend',
    () async {
      final firestore = _ScriptedFirestore();
      final store = _store(firestore, flushThreshold: 1);

      // Every commit is gated: if appendEvent awaited the network write, the
      // await below would never complete (and the batch would stay pending).
      firestore.commitGate = Completer<void>();

      await store.appendEvent(_event('e1', 0));
      expect(firestore.commitCalls, 1, reason: 'threshold 1 flushed at once');

      // A second append returns while the first batch is still stuck on the
      // gate: its flush is serialized behind the blocked one.
      await store.appendEvent(_event('e2', 1));
      expect(firestore.commitCalls, 1, reason: 'still blocked behind batch 1');

      // Release the gate; both batches land, e2 after e1.
      firestore.commitGate!.complete();
      await store.flush();

      expect(firestore.committedBatches.length, 2);
      expect(firestore.committedBatches[0].single.path, _eventPath('e1'));
      expect(firestore.committedBatches[1].single.path, _eventPath('e2'));
    },
  );

  test('flush writes buffered events in order with the exact schema', () async {
    final firestore = _ScriptedFirestore();
    final store = _store(firestore, flushThreshold: 20);

    final events = [_event('e1', 0), _event('e2', 1), _event('e3', 2)];
    for (final event in events) {
      await store.appendEvent(event);
    }
    expect(
      firestore.commitCalls,
      0,
      reason: 'below threshold and timer is long, nothing flushed yet',
    );

    await store.flush();

    expect(firestore.committedBatches.length, 1);
    final writes = firestore.committedBatches.single;
    expect(writes.length, 3);
    for (var i = 0; i < events.length; i++) {
      // Exact document id and persisted field shape are preserved.
      expect(writes[i].path, _eventPath(events[i].id));
      expect(writes[i].data, equals(events[i].toJson()));
    }
  });

  test(
    'close drains every pending event and later appends are discarded',
    () async {
      final firestore = _ScriptedFirestore();
      final store = _store(firestore, flushThreshold: 20);

      final events = [_event('e1', 0), _event('e2', 1), _event('e3', 2)];
      for (final event in events) {
        await store.appendEvent(event);
      }
      expect(firestore.commitCalls, 0);

      await store.close();

      expect(firestore.committedBatches.length, 1);
      final writes = firestore.committedBatches.single;
      expect(writes.map((write) => write.path).toList(), [
        _eventPath('e1'),
        _eventPath('e2'),
        _eventPath('e3'),
      ]);

      // Appends after close are discarded, never written.
      await store.appendEvent(_event('e4', 3));
      await store.flush();
      expect(firestore.commitCalls, 1);

      // close is idempotent and drain-once.
      await store.close();
      expect(firestore.commitCalls, 1);
    },
  );
}
