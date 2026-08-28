// ignore_for_file: depend_on_referenced_packages
//
// firebase_core_platform_interface is a transitive dependency that is imported
// deliberately: the fake [FirebasePlatform] registered here lets us construct
// the [FirestoreAgentStore] required by [AssistantAgentServices] without a real
// Firebase backend (the store is never queried by this test).

import 'dart:async';

import 'package:agent_harness_core/agent_harness_core.dart';
import 'package:agent_harness_flutter/agent_harness_flutter.dart';
import 'package:agent_harness_workflows/agent_harness_workflows.dart';
import 'package:billflow/features/ai_assistant/ai_assistant_provider.dart';
import 'package:billflow/shared/services/agent_service.dart';
import 'package:billflow/shared/services/firestore_agent_store.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

/// Registers a fake [FirebasePlatform] so [Firebase.app()] succeeds; the
/// [FirestoreAgentStore] only builds the Firestore facade here and is never
/// queried, so no real Firebase backend is involved.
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

/// Model provider for the never-used runtime: the scripted controller below
/// overrides [AgentHarnessController.sendMessage], so no real run starts.
final class _StubModelProvider extends BaseModelProvider
    implements ModelCatalog {
  _StubModelProvider();

  @override
  String get providerId => 'stub';

  @override
  Future<List<ModelDescriptor>> listModels() async => const [];

  @override
  Stream<ModelEvent> complete(
    ModelRequest request, {
    CancellationToken? cancellationToken,
  }) async* {
    yield const ModelStreamDone();
  }
}

/// Scripted [AgentHarnessController] that reproduces the real race: the run
/// only becomes visible (`currentRunId` non-null, i.e. the AgentRunStarted
/// event) when [runStartCompleter] is completed. [cancelRun] mirrors the real
/// controller's no-op-until-runId semantics while counting effective cancels.
final class _ScriptedController extends AgentHarnessController {
  _ScriptedController({required super.runtime, required super.store});

  final Completer<void> runStartCompleter = Completer<void>();
  int cancelCalls = 0;
  String? _runId;
  bool _processing = false;

  @override
  String? get currentRunId => _runId;

  @override
  bool get isProcessing => _processing;

  @override
  Future<void> sendMessage(
    String text, {
    String? modelId,
    Map<String, Object?>? metadata,
    String? systemPrompt,
  }) async {
    _processing = true;
    notifyListeners();
    // The gap between send and AgentRunStarted where currentRunId is still
    // null — exactly the window the old cancel-before-start bug hit.
    await runStartCompleter.future;
    _runId = 'run-1';
    notifyListeners();
  }

  @override
  Future<void> cancelRun() async {
    if (_runId == null) return; // Matches the real controller pre-start no-op.
    cancelCalls++;
    _processing = false;
    _runId = null;
    notifyListeners();
  }
}

void main() {
  late _ScriptedController controller;
  late AssistantAgentServices services;
  late AiAssistantNotifier notifier;

  setUp(() async {
    Firebase.delegatePackingProperty = _FakeFirebasePlatform();

    final clock = const SystemClock();
    final ids = SequentialIdGenerator(prefix: 'test');
    final store = InMemoryAgentStore(clock: clock, idGenerator: ids);
    final model = _StubModelProvider();
    final runtime = SingleAgentRuntime(
      modelProvider: model,
      store: store,
      toolResolver: MapToolResolver(const <Tool>[]),
      clock: clock,
      idGenerator: ids,
      toolApprovalController: AutoApproveToolApprovalController(),
    );

    controller = _ScriptedController(runtime: runtime, store: store);

    SubagentRunner newSubagent() => SubagentRunner(
      store: store,
      runtimeFactory: () => runtime,
      toolResolver: MapToolResolver(const <Tool>[]),
    );
    final backgroundAgents = BackgroundAgentRunner(
      store: store,
      newRunner: newSubagent,
      runtimeFactory: () => runtime,
      clock: clock,
      idGenerator: ids,
    );
    final workflowRuntime = DefaultWorkflowRuntime(
      store: InMemoryWorkflowStore(),
      nodeExecutor: DefaultWorkflowNodeExecutor(
        agentExecutor: SubagentWorkflowAgentExecutor(subagents: newSubagent),
        toolResolver: MapToolResolver(const <Tool>[]),
        idGenerator: ids,
        toolApprovalController: AutoApproveToolApprovalController(),
      ),
      clock: clock,
      idGenerator: ids,
    );

    services = AssistantAgentServices(
      controller: controller,
      store: FirestoreAgentStore(uid: 'test', clock: clock, idGenerator: ids),
      interactions: InMemoryUserInteractionController(clock: clock),
      backgroundAgents: backgroundAgents,
      workflowRuntime: workflowRuntime,
      modelCatalog: model,
      provider: model,
      skillCatalogue: '',
      approvals: BillFlowToolApprovalController(store: store, clock: clock),
      ready: Future<void>.value(),
    );

    // A real session id is required: the provider only surfaces approval
    // requests filed under the conversation currently on screen.
    await controller.createSession(title: 'Test');
    expect(controller.currentSessionId, isNotNull);

    notifier = AiAssistantNotifier(services);
  });

  tearDown(() async {
    notifier.dispose();
    await services.dispose();
  });

  test(
    'cancel before AgentRunStarted is delivered exactly once when the run starts',
    () async {
      final sendFuture = notifier.sendMessage('merhaba');

      // Stop is tapped while the run is still pending (no runId yet).
      await notifier.cancelRun();
      expect(controller.cancelCalls, 0);

      // The delayed AgentRunStarted finally lands.
      controller.runStartCompleter.complete();
      await Future<void>.delayed(Duration.zero);

      // The latched cancel was delivered exactly once.
      expect(controller.cancelCalls, 1);

      // Later notifications (run teardown, etc.) must not cancel again.
      controller.notifyListeners();
      await Future<void>.delayed(Duration.zero);
      expect(controller.cancelCalls, 1);

      await sendFuture;
    },
  );

  ToolApprovalRequest approvalRequest({
    required String id,
    required String sessionId,
    required String runId,
    required String toolName,
    String argumentsJson = '{}',
  }) => ToolApprovalRequest(
    id: id,
    sessionId: sessionId,
    runId: runId,
    toolCallId: 'call-$id',
    toolName: toolName,
    argumentsJson: argumentsJson,
    createdAt: DateTime.now().toUtc(),
  );

  group('tool approval gating', () {
    test(
      'read-only financial tools auto-approve without a pending prompt',
      () async {
        final request = approvalRequest(
          id: 'bills',
          sessionId: controller.currentSessionId!,
          runId: 'run-1',
          toolName: 'get_bills',
        );

        final record = await services.approvals.requestApproval(request);

        expect(record.status, ToolApprovalStatus.approved);
        expect(record.decision, ToolApprovalDecision.approveOnce);
        expect(notifier.pendingApproval, isNull);
        expect(notifier.isAwaitingApproval, isFalse);
      },
    );

    test(
      'spawn_agent is gated: surfaced as pending and blocked until approval',
      () async {
        final request = approvalRequest(
          id: 'spawn',
          sessionId: controller.currentSessionId!,
          runId: 'run-2',
          toolName: 'spawn_agent',
          argumentsJson: '{"agents":[{"prompt":"analyze bills in parallel"}]}',
        );

        final pendingFuture = services.approvals.requestApproval(request);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        // The provider surfaced a clear confirmation and the tool has NOT been
        // allowed to run yet.
        final pending = notifier.pendingApproval;
        expect(pending, isNotNull);
        expect(pending!.approvalId, 'spawn');
        expect(pending.toolName, 'spawn_agent');
        expect(pending.isSubagentSpawn, isTrue);
        expect(pending.isConsequentialSpawn, isTrue);
        expect(pending.label, 'Alt ajan başlat');
        expect(pending.arguments['agents'], isNotNull);
        expect(notifier.isAwaitingApproval, isTrue);

        // The gated call is still blocked: nothing resolved it before approval.
        var resolvedBeforeApproval = false;
        unawaited(
          pendingFuture.whenComplete(() {
            resolvedBeforeApproval = true;
          }),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(resolvedBeforeApproval, isFalse);

        await notifier.approveApproval();

        final record = await pendingFuture;
        expect(record.status, ToolApprovalStatus.approved);
        expect(record.decision, ToolApprovalDecision.approveOnce);
        expect(notifier.pendingApproval, isNull);
        expect(notifier.isAwaitingApproval, isFalse);
      },
    );

    test('rejectApproval rejects the gated call with a clear reason', () async {
      final request = approvalRequest(
        id: 'reject',
        sessionId: controller.currentSessionId!,
        runId: 'run-3',
        toolName: 'spawn_agent',
        argumentsJson: '{"agents":[{"prompt":"parallel analysis"}]}',
      );

      final pendingFuture = services.approvals.requestApproval(request);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(notifier.pendingApproval, isNotNull);

      await notifier.rejectApproval();

      final record = await pendingFuture;
      expect(record.status, ToolApprovalStatus.rejected);
      expect(record.decision, ToolApprovalDecision.reject);
      expect(record.response['reason'], 'Kullanıcı onayı reddetti');
      expect(notifier.pendingApproval, isNull);
    });

    test('cancelPendingApproval cancels the gated call', () async {
      final request = approvalRequest(
        id: 'cancel',
        sessionId: controller.currentSessionId!,
        runId: 'run-4',
        toolName: 'spawn_workflow',
        argumentsJson: '{"workflowId":"monthly-financial-review","input":{}}',
      );

      final pendingFuture = services.approvals.requestApproval(request);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(notifier.pendingApproval, isNotNull);
      expect(notifier.pendingApproval!.isWorkflowSpawn, isTrue);

      await notifier.cancelPendingApproval();

      final record = await pendingFuture;
      expect(record.status, ToolApprovalStatus.cancelled);
      expect(record.decision, ToolApprovalDecision.cancel);
      expect(notifier.pendingApproval, isNull);
    });

    test('approvals filed under another session are not surfaced', () async {
      final request = approvalRequest(
        id: 'other',
        sessionId: 'some-other-session',
        runId: 'run-5',
        toolName: 'spawn_agent',
      );

      final pendingFuture = services.approvals.requestApproval(request);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(notifier.pendingApproval, isNull);
      expect(notifier.isAwaitingApproval, isFalse);

      // Resolve the waiter so nothing leaks into teardown.
      await services.approvals.resolveApproval(
        'other',
        ToolApprovalDecision.cancel,
      );
      await pendingFuture;
    });

    test(
      'approveApproval/rejectApproval are no-ops with nothing pending',
      () async {
        await notifier.approveApproval();
        await notifier.rejectApproval();
        expect(notifier.pendingApproval, isNull);
      },
    );
  });
}
