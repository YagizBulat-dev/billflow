import 'dart:async';

import 'package:agent_harness_core/agent_harness_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Firestore-backed, browser-safe Agent Harness persistence.
///
/// Every path is rooted under one authenticated UID. This prevents a
/// controller created for one account from reading another account's agent
/// transcript, approvals, or runs.
///
/// Agent events are NOT written one `.set()` per event. [appendEvent] runs on
/// the harness's hot path (once per token), so it enqueues the write in an
/// in-memory buffer and returns immediately; a flush writes the buffered
/// events in one `WriteBatch` on a short timer/threshold. Flushes are
/// serialized through an internal chain so events are never written out of
/// order, and [close] drains every pending event (including terminal events
/// such as `AgentRunCancelled`) before the store is torn down.
final class FirestoreAgentStore implements AgentStore, ToolApprovalStore {
  FirestoreAgentStore({
    required this._uid,
    FirebaseFirestore? firestore,
    Clock? clock,
    IdGenerator? idGenerator,
    this._flushInterval = const Duration(milliseconds: 100),
    this._flushThreshold = 20,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _clock = clock ?? const SystemClock(),
       _ids = idGenerator ?? RandomIdGenerator();

  /// Firestore caps a single `WriteBatch` at 500 writes.
  static const int _maxBatchWrites = 500;

  final String _uid;
  final FirebaseFirestore _firestore;
  final Clock _clock;
  final IdGenerator _ids;

  /// How long buffered events may sit before they are flushed.
  final Duration _flushInterval;

  /// Buffer size that triggers an immediate flush (whichever comes first).
  final int _flushThreshold;

  /// Events queued for the next flush, in append order.
  final List<_PendingEventWrite> _pendingEvents = [];

  /// Pending timer that triggers the time-based flush.
  Timer? _flushTimer;

  /// Serializes flushes so batches are committed in order and never overlap.
  Future<void> _flushChain = Future<void>.value();

  /// True once [close] has been called; new events are then discarded.
  bool _closed = false;

  CollectionReference<Map<String, dynamic>> get _root =>
      _firestore.collection('users').doc(_uid).collection('aiSessions');

  CollectionReference<Map<String, dynamic>> get _approvals =>
      _firestore.collection('users').doc(_uid).collection('aiApprovals');

  CollectionReference<Map<String, dynamic>> get _grants =>
      _firestore.collection('users').doc(_uid).collection('aiToolGrants');

  DocumentReference<Map<String, dynamic>> _sessionRef(String id) =>
      _root.doc(id);

  DocumentReference<Map<String, dynamic>> _runRef(
    String sessionId,
    String id,
  ) => _sessionRef(sessionId).collection('runs').doc(id);

  DocumentReference<Map<String, dynamic>> _messageRef(
    String sessionId,
    String id,
  ) => _sessionRef(sessionId).collection('messages').doc(id);

  DocumentReference<Map<String, dynamic>> _eventRef(
    String sessionId,
    String runId,
    String id,
  ) => _runRef(sessionId, runId).collection('events').doc(id);

  DocumentReference<Map<String, dynamic>> _toolCallRef(
    String sessionId,
    String runId,
    String id,
  ) => _runRef(sessionId, runId).collection('toolCalls').doc(id);

  @override
  Future<Session> createSession({
    String? title,
    String? selectedModelId,
    Map<String, Object?> metadata = const {},
    String? parentRunId,
  }) async {
    final now = _clock.now().toUtc();
    final session = Session(
      id: _ids.nextId('session'),
      title: title?.trim().isEmpty == true ? null : title?.trim(),
      selectedModelId: selectedModelId,
      createdAt: now,
      updatedAt: now,
      metadata: metadata,
      parentRunId: parentRunId,
    );
    await _sessionRef(session.id).set({
      ..._data(session.toJson()),
      'parentRunId': parentRunId,
      'activeRunId': null,
    });
    return session;
  }

  @override
  Future<List<SessionSummary>> listSessions() async {
    final snapshot = await _root
        .where('parentRunId', isNull: true)
        .orderBy('updatedAt', descending: true)
        .get();

    final summaries = <SessionSummary>[];
    for (final doc in snapshot.docs) {
      final session = _sessionFromSnapshot(doc);
      final messages = await doc.reference.collection('messages').get();
      DateTime? lastMessageAt;
      for (final message in messages.docs) {
        final raw = message.data()['createdAt'];
        final createdAt = _date(raw);
        if (createdAt != null &&
            (lastMessageAt == null || createdAt.isAfter(lastMessageAt))) {
          lastMessageAt = createdAt;
        }
      }
      summaries.add(
        SessionSummary(
          id: session.id,
          title: session.title,
          selectedModelId: session.selectedModelId,
          messageCount: messages.size,
          lastMessageAt: lastMessageAt,
          createdAt: session.createdAt,
          updatedAt: session.updatedAt,
          parentRunId: session.parentRunId,
        ),
      );
    }
    return summaries;
  }

  @override
  Future<Session?> getSession(String sessionId) async {
    final snapshot = await _sessionRef(sessionId).get();
    return snapshot.exists ? _sessionFromSnapshot(snapshot) : null;
  }

  @override
  Future<void> updateSelectedModel(String sessionId, String? modelId) async {
    await _updateSession(sessionId, {
      'selectedModelId': modelId,
      'updatedAt': _clock.now().toUtc().toIso8601String(),
    });
  }

  @override
  Future<void> updateSessionTitle(String sessionId, String? title) async {
    await _updateSession(sessionId, {
      'title': title?.trim().isEmpty == true ? null : title?.trim(),
      'updatedAt': _clock.now().toUtc().toIso8601String(),
    });
  }

  @override
  Future<void> updateSessionPermissionMode(
    String sessionId,
    PermissionMode mode,
  ) async {
    await _updateSession(sessionId, {
      'permissionMode': mode.wireName,
      'updatedAt': _clock.now().toUtc().toIso8601String(),
    });
  }

  @override
  Future<void> updateSessionReasoningEffort(
    String sessionId,
    ModelReasoningEffort? effort,
  ) async {
    await _updateSession(sessionId, {
      'reasoningEffort': effort?.wireName,
      'updatedAt': _clock.now().toUtc().toIso8601String(),
    });
  }

  @override
  Future<void> appendMessage(Message message) async {
    final session = await _sessionRef(message.sessionId).get();
    if (!session.exists) {
      throw AgentStoreException('Session not found: ${message.sessionId}');
    }
    await _messageRef(
      message.sessionId,
      message.id,
    ).set(_data(message.toJson()));
    await _sessionRef(
      message.sessionId,
    ).update({'updatedAt': message.createdAt.toUtc().toIso8601String()});
  }

  @override
  Future<List<Message>> listMessages(String sessionId) async {
    final snapshot = await _sessionRef(
      sessionId,
    ).collection('messages').orderBy('createdAt').get();
    return snapshot.docs
        .map((doc) => Message.fromJson(_object(doc.data())))
        .toList();
  }

  @override
  Future<AgentRun?> tryStartRun({
    required String sessionId,
    required String runId,
    String? modelId,
    Map<String, Object?> metadata = const {},
  }) async {
    final sessionRef = _sessionRef(sessionId);
    final runRef = _runRef(sessionId, runId);
    final startedAt = _clock.now().toUtc();

    return _firestore.runTransaction((transaction) async {
      final sessionSnapshot = await transaction.get(sessionRef);
      if (!sessionSnapshot.exists) return null;

      final data = sessionSnapshot.data() ?? const <String, dynamic>{};
      final activeRunId = data['activeRunId'] as String?;
      if (activeRunId != null && activeRunId.isNotEmpty) {
        final activeSnapshot = await transaction.get(
          _runRef(sessionId, activeRunId),
        );
        final activeData = activeSnapshot.data();
        if (activeData != null) {
          final status = activeData['status'] as String?;
          if (status != null &&
              !AgentRunStatus.fromWireName(status).isTerminal) {
            return null;
          }
        }
      }

      final run = AgentRun(
        id: runId,
        sessionId: sessionId,
        status: AgentRunStatus.running,
        modelId: modelId,
        startedAt: startedAt,
        metadata: metadata,
      );
      transaction.set(runRef, _data(run.toJson()));
      transaction.update(sessionRef, {
        'activeRunId': runId,
        'updatedAt': startedAt.toIso8601String(),
      });
      return run;
    });
  }

  @override
  Future<void> finishRun({
    required String runId,
    required AgentRunStatus status,
    String? errorMessage,
  }) async {
    final sessions = await _root.get();
    for (final session in sessions.docs) {
      final runRef = _runRef(session.id, runId);
      final runSnapshot = await runRef.get();
      if (!runSnapshot.exists) continue;

      final finishedAt = _clock.now().toUtc();
      await _firestore.runTransaction((transaction) async {
        final sessionSnapshot = await transaction.get(session.reference);
        final run = await transaction.get(runRef);
        if (!run.exists) return;
        transaction.update(runRef, {
          'status': status.wireName,
          'finishedAt': finishedAt.toIso8601String(),
          'errorMessage': errorMessage,
        });
        if (sessionSnapshot.data()?['activeRunId'] == runId) {
          transaction.update(session.reference, {
            'activeRunId': null,
            'updatedAt': finishedAt.toIso8601String(),
          });
        }
      });
      return;
    }
    throw AgentStoreException('Run not found: $runId');
  }

  @override
  Future<AgentRun?> getRun(String runId) async {
    final sessions = await _root.get();
    for (final session in sessions.docs) {
      final snapshot = await _runRef(session.id, runId).get();
      if (snapshot.exists) return AgentRun.fromJson(_object(snapshot.data()!));
    }
    return null;
  }

  @override
  Future<AgentRun?> getActiveRun(String sessionId) async {
    final session = await _sessionRef(sessionId).get();
    final runId = session.data()?['activeRunId'] as String?;
    if (runId == null || runId.isEmpty) return null;
    final run = await _runRef(sessionId, runId).get();
    if (!run.exists) return null;
    final result = AgentRun.fromJson(_object(run.data()!));
    return result.status.isTerminal ? null : result;
  }

  @override
  Future<void> upsertToolCall(ToolCallRecord record) async {
    await _toolCallRef(
      record.sessionId,
      record.runId,
      record.id,
    ).set(_data(record.toJson()));
  }

  @override
  Future<List<ToolCallRecord>> listToolCalls(String runId) async {
    final sessions = await _root.get();
    for (final session in sessions.docs) {
      final run = await _runRef(session.id, runId).get();
      if (!run.exists) continue;
      final calls = await run.reference.collection('toolCalls').get();
      return calls.docs
          .map((doc) => ToolCallRecord.fromJson(_object(doc.data())))
          .toList();
    }
    return const [];
  }

  @override
  Future<void> appendEvent(AgentEvent event) async {
    if (_closed) {
      // close() already drained the buffer and the harness has been torn
      // down, so an event racing in after dispose (a run unwinding) is
      // discarded: there is no reader left to persist it for.
      return;
    }
    _pendingEvents.add(
      _PendingEventWrite(
        ref: _eventRef(event.sessionId, event.runId, event.id),
        data: _data(event.toJson()),
      ),
    );
    if (_pendingEvents.length >= _flushThreshold) {
      _flushTimer?.cancel();
      _flushTimer = null;
      unawaited(_flush());
    } else {
      _flushTimer ??= Timer(_flushInterval, () {
        _flushTimer = null;
        unawaited(_flush());
      });
    }
  }

  /// Persists all currently buffered events, resolving when they are written.
  ///
  /// Idempotent and safe to call while [appendEvent] is still enqueueing:
  /// flushes are serialized, so events are always committed in append order.
  Future<void> flush() {
    _flushTimer?.cancel();
    _flushTimer = null;
    return _flush();
  }

  /// Drains the event buffer and marks the store closed.
  ///
  /// Every event buffered so far is flushed (best-effort) before this
  /// resolves, so terminal events emitted during teardown are not lost. After
  /// [close], [appendEvent] discards incoming events; see that method.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _flushTimer?.cancel();
    _flushTimer = null;
    await _flush();
  }

  /// Enqueues a drain on the serialized flush chain and returns it.
  ///
  /// Errors are swallowed here: event persistence is best-effort and a failed
  /// batch must not wedge the chain (which would block every later event and
  /// the final [close] drain). Failed writes are dropped, never re-enqueued,
  /// so the ordering of surviving writes is preserved.
  Future<void> _flush() {
    _flushChain = _flushChain.then((_) => _writeBufferedEvents()).catchError((
      Object error,
      StackTrace stackTrace,
    ) {
      // Best-effort persistence: see doc comment on _flush.
    });
    return _flushChain;
  }

  Future<void> _writeBufferedEvents() async {
    if (_pendingEvents.isEmpty) return;
    final writes = List<_PendingEventWrite>.of(_pendingEvents);
    _pendingEvents.clear();
    // Chunk at the Firestore WriteBatch limit while preserving write order.
    for (var i = 0; i < writes.length; i += _maxBatchWrites) {
      final end = i + _maxBatchWrites < writes.length
          ? i + _maxBatchWrites
          : writes.length;
      final batch = _firestore.batch();
      for (final write in writes.sublist(i, end)) {
        batch.set(write.ref, write.data);
      }
      await batch.commit();
    }
  }

  @override
  Future<List<AgentEvent>> listEvents(String runId) async {
    final sessions = await _root.get();
    for (final session in sessions.docs) {
      final run = await _runRef(session.id, runId).get();
      if (!run.exists) continue;
      final events = await run.reference
          .collection('events')
          .orderBy('sequence')
          .get();
      return events.docs
          .map((doc) => AgentEvent.fromJson(_object(doc.data())))
          .toList();
    }
    return const [];
  }

  @override
  Future<void> saveApprovalRecord(ToolApprovalRecord record) async {
    await _approvals.doc(record.id).set(_data(record.toJson()));
  }

  @override
  Future<ToolApprovalRecord?> getApprovalRecord(String approvalId) async {
    final snapshot = await _approvals.doc(approvalId).get();
    return snapshot.exists
        ? ToolApprovalRecord.fromJson(_object(snapshot.data()!))
        : null;
  }

  @override
  Future<List<ToolApprovalRecord>> listPendingApprovals({
    String? sessionId,
    String? runId,
  }) async {
    final snapshot = await _approvals
        .where('status', isEqualTo: 'pending')
        .get();
    return snapshot.docs
        .map((doc) => ToolApprovalRecord.fromJson(_object(doc.data())))
        .where(
          (record) =>
              (sessionId == null || record.sessionId == sessionId) &&
              (runId == null || record.runId == runId),
        )
        .toList();
  }

  @override
  Future<ToolApprovalRecord?> tryResolveApproval({
    required String approvalId,
    required ToolApprovalStatus status,
    required ToolApprovalDecision decision,
    Map<String, Object?> response = const {},
    required DateTime resolvedAt,
  }) async {
    final ref = _approvals.doc(approvalId);
    return _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) return null;
      final current = ToolApprovalRecord.fromJson(_object(snapshot.data()!));
      if (current.status.isTerminal) return current;
      final resolved = current.copyWith(
        status: status,
        decision: decision,
        response: response,
        resolvedAt: resolvedAt,
      );
      transaction.set(ref, _data(resolved.toJson()));
      return resolved;
    });
  }

  @override
  Future<bool> hasSessionToolGrant({
    required String sessionId,
    required String toolName,
  }) async {
    final snapshot = await _grants.doc(_grantId(sessionId, toolName)).get();
    return snapshot.exists;
  }

  @override
  Future<void> grantSessionTool({
    required String sessionId,
    required String toolName,
    required DateTime grantedAt,
  }) async {
    await _grants.doc(_grantId(sessionId, toolName)).set({
      'sessionId': sessionId,
      'toolName': toolName,
      'grantedAt': grantedAt.toUtc().toIso8601String(),
    });
  }

  Future<void> _updateSession(
    String sessionId,
    Map<String, Object?> updates,
  ) async {
    final ref = _sessionRef(sessionId);
    final snapshot = await ref.get();
    if (!snapshot.exists) {
      throw AgentStoreException('Session not found: $sessionId');
    }
    await ref.update(_data(updates));
  }

  Session _sessionFromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = _object(snapshot.data()!);
    data['id'] = snapshot.id;
    return Session.fromJson(data);
  }

  String _grantId(String sessionId, String toolName) =>
      '${sessionId}_${toolName.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')}';

  Map<String, Object?> _object(Map<String, dynamic> data) =>
      data.map((key, value) => MapEntry(key, _value(value)));

  Object? _value(Object? value) {
    if (value is Timestamp) return value.toDate().toUtc().toIso8601String();
    if (value is Map) {
      return value.map((key, item) => MapEntry(key.toString(), _value(item)));
    }
    if (value is List) return value.map(_value).toList(growable: false);
    return value;
  }

  Map<String, dynamic> _data(Map<String, Object?> value) =>
      value.map((key, item) => MapEntry(key, _firebaseValue(item)));

  Object? _firebaseValue(Object? value) {
    if (value is Map) {
      return value.map(
        (key, item) => MapEntry(key.toString(), _firebaseValue(item)),
      );
    }
    if (value is List) return value.map(_firebaseValue).toList(growable: false);
    return value;
  }

  DateTime? _date(Object? value) {
    if (value is DateTime) return value.toUtc();
    if (value is Timestamp) return value.toDate().toUtc();
    if (value is String) return DateTime.tryParse(value)?.toUtc();
    return null;
  }
}

/// A single agent event queued for batched persistence.
///
/// Holds the exact document reference and field shape that [appendEvent] used
/// to write directly, so buffering changes nothing about the persisted schema.
final class _PendingEventWrite {
  _PendingEventWrite({required this.ref, required this.data});

  final DocumentReference<Map<String, dynamic>> ref;
  final Map<String, dynamic> data;
}
