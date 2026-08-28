// ignore_for_file: depend_on_referenced_packages
//
// Widget tests for the AI Assistant screen. They cover the task-2/3/5
// behaviours:
//   * a pending consequential tool call renders an in-conversation
//     confirmation panel that explains the exact action category WITHOUT
//     dumping the raw (possibly sensitive) tool arguments,
//   * 'Evet, başlat' approves the gated call once, 'Hayır' rejects it with a
//     clear reason, and the panel disappears either way,
//   * the header exposes exactly two actions (New Conversation, History) and
//     no longer shows the removed shield / lightbulb / settings-slider icons.
//
// The real [AiAssistantNotifier] is driven through a full in-memory harness
// (exactly like ai_assistant_provider_test.dart) so the panel is exercised
// over the real approval stream, not a mocked provider.

import 'dart:async';

import 'package:agent_harness_core/agent_harness_core.dart';
import 'package:agent_harness_flutter/agent_harness_flutter.dart';
import 'package:agent_harness_workflows/agent_harness_workflows.dart';
import 'package:billflow/features/ai_assistant/ai_assistant_provider.dart';
import 'package:billflow/features/ai_assistant/screens/ai_assistant_screen.dart';
import 'package:billflow/shared/providers/providers.dart';
import 'package:billflow/shared/services/agent_service.dart';
import 'package:billflow/shared/services/firestore_agent_store.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;

/// Registers a fake [FirebasePlatform] so [Firebase.app()] (reached through
/// [FirestoreAgentStore]) succeeds; the Firestore facade is never queried.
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

/// Model provider for the never-used runtime: no real run ever starts in these
/// tests, the screen is exercised purely through the approval stream.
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

class _ScreenHarness {
  _ScreenHarness({required this.services, required this.notifier});

  final AssistantAgentServices services;
  final AiAssistantNotifier notifier;
}

Future<_ScreenHarness> _buildHarness() async {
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

  final controller = AgentHarnessController(runtime: runtime, store: store);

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

  final services = AssistantAgentServices(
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

  // A real session is required: the provider only surfaces approvals filed
  // under the conversation currently on screen.
  await controller.createSession(title: 'Test');

  return _ScreenHarness(
    services: services,
    notifier: AiAssistantNotifier(services),
  );
}

void main() {
  late _ScreenHarness harness;

  setUp(() async {
    Firebase.delegatePackingProperty = _FakeFirebasePlatform();
    harness = await _buildHarness();
  });

  tearDown(() async {
    await harness.services.dispose();
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWith((ref) => Stream<User?>.empty()),
          aiAssistantProvider.overrideWith((ref) => harness.notifier),
        ],
        child: shadcn.ShadcnApp(
          home: const Scaffold(body: AiAssistantScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  ToolApprovalRequest approvalRequest({
    required String id,
    required String sessionId,
    required String toolName,
    String argumentsJson = '{}',
  }) => ToolApprovalRequest(
    id: id,
    sessionId: sessionId,
    runId: 'run-1',
    toolCallId: 'call-$id',
    toolName: toolName,
    argumentsJson: argumentsJson,
    createdAt: DateTime.now().toUtc(),
  );

  group('toolbar', () {
    testWidgets(
      'header exposes exactly New Conversation and History, no removed icons',
      (tester) async {
        await pumpScreen(tester);

        expect(find.byTooltip('Yeni konuşma'), findsOneWidget);
        expect(find.byTooltip('Konuşmalar'), findsOneWidget);
        expect(find.byIcon(Icons.add_comment_outlined), findsOneWidget);
        expect(find.byIcon(Icons.history_rounded), findsOneWidget);

        // Removed header controls must not be present anywhere on screen.
        expect(find.byIcon(Icons.shield_outlined), findsNothing);
        expect(find.byIcon(Icons.psychology_outlined), findsNothing);
        expect(find.byIcon(Icons.tune_rounded), findsNothing);
      },
    );
  });

  group('pending approval confirmation', () {
    testWidgets(
      'shows the action category without raw arguments and approves once',
      (tester) async {
        await pumpScreen(tester);

        final sessionId = harness.services.controller.currentSessionId!;
        final pendingFuture = harness.services.approvals.requestApproval(
          approvalRequest(
            id: 'spawn',
            sessionId: sessionId,
            toolName: 'spawn_agent',
            argumentsJson:
                '{"agents":[{"prompt":"analyze bills in parallel"}]}',
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Exact action category is explained; the raw (sensitive) prompt from
        // the arguments is never dumped into the conversation.
        expect(find.text('Alt ajan başlat'), findsOneWidget);
        expect(find.text('Evet, başlat'), findsOneWidget);
        expect(find.text('Hayır'), findsOneWidget);
        expect(find.textContaining('analyze bills'), findsNothing);
        expect(find.textContaining('agents'), findsNothing);

        await tester.tap(find.text('Evet, başlat'));
        await tester.pumpAndSettle();

        final record = await pendingFuture;
        expect(record.status, ToolApprovalStatus.approved);
        expect(record.decision, ToolApprovalDecision.approveOnce);
        expect(find.text('Alt ajan başlat'), findsNothing);
      },
    );

    testWidgets('Hayır rejects the gated call with a clear reason', (
      tester,
    ) async {
      await pumpScreen(tester);

      final sessionId = harness.services.controller.currentSessionId!;
      final pendingFuture = harness.services.approvals.requestApproval(
        approvalRequest(
          id: 'reject',
          sessionId: sessionId,
          toolName: 'spawn_agent',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Alt ajan başlat'), findsOneWidget);

      await tester.tap(find.text('Hayır'));
      await tester.pumpAndSettle();

      final record = await pendingFuture;
      expect(record.status, ToolApprovalStatus.rejected);
      expect(record.decision, ToolApprovalDecision.reject);
      expect(record.response['reason'], 'Kullanıcı onayı reddetti');
      expect(find.text('Alt ajan başlat'), findsNothing);
    });

    testWidgets('a workflow spawn gets its own category and stays gated', (
      tester,
    ) async {
      await pumpScreen(tester);

      final sessionId = harness.services.controller.currentSessionId!;
      final pendingFuture = harness.services.approvals.requestApproval(
        approvalRequest(
          id: 'workflow',
          sessionId: sessionId,
          toolName: 'spawn_workflow',
          argumentsJson: '{"workflowId":"monthly-financial-review","input":{}}',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Workflow çalıştır'), findsOneWidget);
      expect(find.text('Evet, başlat'), findsOneWidget);
      expect(find.text('Hayır'), findsOneWidget);
      // The raw workflow id/input is not exposed either.
      expect(find.textContaining('monthly-financial-review'), findsNothing);

      await tester.tap(find.text('Evet, başlat'));
      await tester.pumpAndSettle();

      final record = await pendingFuture;
      expect(record.status, ToolApprovalStatus.approved);
      expect(find.text('Workflow çalıştır'), findsNothing);
    });
  });
}
