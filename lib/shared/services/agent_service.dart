import 'dart:async';

import 'package:agent_harness_core/agent_harness_core.dart';
import 'package:agent_harness_flutter/agent_harness_flutter.dart';
import 'package:agent_harness_models/agent_harness_models.dart';
import 'package:agent_harness_workflows/agent_harness_workflows.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/providers.dart';
import 'ai_config.dart';
import 'firebase_openrouter_transport.dart';
import 'firestore_agent_store.dart';

final _financialSkills = <SkillDescriptor>[
  SkillDescriptor(
    name: 'financial-analysis',
    description:
        'Analyze bills, subscriptions, budgets, and payments before giving financial advice.',
    loadBody: () async => '''
Use get_bill_summary, get_bills, get_subscriptions, get_budget, and analyze_spending only when needed.
State the period used, separate facts from suggestions, and never invent user figures.
When costs or risk are unclear, use ask_user with concise selectable options.
''',
  ),
  SkillDescriptor(
    name: 'subscription-review',
    description:
        'Review active subscriptions and identify practical savings opportunities.',
    loadBody: () async => '''
Load the available subscription and bill data before recommending cancellations.
Normalize yearly plans to monthly costs, explain the tradeoff, and present a short prioritized list.
Do not claim usage data unless the user supplied it.
''',
  ),
  SkillDescriptor(
    name: 'budget-risk',
    description:
        'Assess budget pressure, upcoming obligations, and concrete risk mitigations.',
    loadBody: () async => '''
Compare observed spending with budget limits and identify due dates or categories that need attention.
Use cautious language for forecasts and give actions that the user can take now.
''',
  ),
];

final _monthlyFinancialReview = WorkflowDefinition(
  id: 'monthly-financial-review',
  version: 1,
  name: 'Aylık Finansal İnceleme',
  description: 'Fatura, abonelik ve bütçe risklerini paralel analiz eder.',
  limits: const WorkflowLimits(maxNodes: 6, maxParallelNodes: 2),
  graph: const WorkflowGraph(
    entryNodeIds: {'spending', 'subscriptions'},
    nodes: {
      'spending': AgentNode(
        id: 'spending',
        name: 'Harcama analizi',
        systemPrompt:
            'Türkçe finans analisti olarak yalnızca verilen verilerle çalış.',
        prompt: 'Mevcut dönem harcama ve bütçe risklerini analiz et.',
        outputArtifactType: 'spending-analysis',
      ),
      'subscriptions': AgentNode(
        id: 'subscriptions',
        name: 'Abonelik analizi',
        systemPrompt: 'Türkçe abonelik maliyet analisti olarak çalış.',
        prompt:
            'Aktif aboneliklerin maliyet ve tasarruf fırsatlarını analiz et.',
        outputArtifactType: 'subscription-analysis',
      ),
      'summary': ReducerNode(
        id: 'summary',
        name: 'Finansal özet',
        systemPrompt:
            'Türkçe finans asistanı olarak kısa, eyleme dönük bir özet oluştur.',
        prompt:
            'Analizleri kullanıcı için önceliklendirilmiş bir finans planına dönüştür.',
        inputNodeIds: ['spending', 'subscriptions'],
        outputArtifactType: 'monthly-review',
        dependencies: {'spending', 'subscriptions'},
      ),
    },
    edges: [
      WorkflowEdge(sourceNodeId: 'spending', targetNodeId: 'summary'),
      WorkflowEdge(sourceNodeId: 'subscriptions', targetNodeId: 'summary'),
    ],
  ),
);

// --- Tool approval policy ---
//
// Every tool call in the harness is gated: [SingleAgentRuntime] blocks on
// [ToolApprovalController.requestApproval] before executing ANY tool that does
// not opt out via [NoApprovalRequired]. BillFlow used to disable that gate with
// an `approvalGateCallback` that auto-approved every call. This controller
// replaces that blanket approval with a policy:
//
// * Read-only local financial/query tools are approved immediately without a
//   prompt — they cannot mutate state, reach external services, or spawn work.
// * Everything else (subagent spawn, workflow spawn, and any future external
//   or data-mutating tool) is surfaced as a blocking approval request. The
//   host resolves it through [BillFlowToolApprovalController.resolveApproval];
//   until then the runtime is stuck at the gate and the tool cannot execute.

/// Tool names that only read local user data and never mutate state, reach an
/// external service, or spawn subagent/workflow work.
///
/// `ask_user` and `permission_mode` are the harness's own permission
/// interactions ([NoApprovalRequired]) and never reach this gate, but listing
/// them here keeps the policy self-describing and fail-open if that marker is
/// ever bypassed.
const _autoApprovedToolNames = <String>{
  'get_bills',
  'get_subscriptions',
  'get_budget',
  'analyze_spending',
  'get_bill_summary',
  'skill',
  'ask_user',
  'permission_mode',
};

/// Policy-gated [ToolApprovalController] shared by every execution site: the
/// agent loop, workflow tool nodes, and spawned subagents.
///
/// Read-only tools in [_autoApprovedToolNames] are approved immediately and
/// silently. Consequential tools are forwarded to a blocking
/// [InMemoryToolApprovalController] and broadcast on [onRequested]; the host
/// resolves them through [resolveApproval] (or the underlying controller) and
/// only then does the tool execute.
final class BillFlowToolApprovalController implements ToolApprovalController {
  BillFlowToolApprovalController({ToolApprovalStore? store, Clock? clock})
    : _inner = InMemoryToolApprovalController(store: store, clock: clock),
      _store = store,
      _clock = clock ?? const SystemClock();

  final InMemoryToolApprovalController _inner;
  final ToolApprovalStore? _store;
  final Clock _clock;

  final _requested = StreamController<ToolApprovalRequest>.broadcast();
  final _resolved = StreamController<ToolApprovalRecord>.broadcast();

  /// Gated requests awaiting explicit user confirmation.
  Stream<ToolApprovalRequest> get onRequested => _requested.stream;

  /// Terminal resolutions (approved/rejected/cancelled) of gated requests.
  Stream<ToolApprovalRecord> get onResolved => _resolved.stream;

  @override
  Future<ToolApprovalRecord> requestApproval(
    ToolApprovalRequest request,
  ) async {
    // Read-only policy: never prompt, never block.
    if (_autoApprovedToolNames.contains(request.toolName)) {
      final now = _clock.now().toUtc();
      final record = ToolApprovalRecord(
        request: request,
        status: ToolApprovalStatus.approved,
        decision: ToolApprovalDecision.approveOnce,
        resolvedAt: now,
      );
      // The runtime pre-saves the request as pending before asking; overwrite
      // it so no phantom `pending` row survives an auto-approved read.
      final store = _store;
      if (store != null) {
        try {
          await store.saveApprovalRecord(record);
        } on Object {
          // Persistence is best-effort; the read still runs.
        }
      }
      return record;
    }

    // A standing session grant means the user already said "always allow this
    // tool" — do not flash a second prompt for it.
    final hasGrant = await _hasGrant(request);
    if (hasGrant) {
      return _inner.requestApproval(request);
    }

    if (!_requested.isClosed) {
      _requested.add(request);
    }
    final record = await _inner.requestApproval(request);
    if (!_resolved.isClosed) {
      _resolved.add(record);
    }
    return record;
  }

  @override
  Future<ToolApprovalRecord> resolveApproval(
    String approvalId,
    ToolApprovalDecision decision, {
    Map<String, Object?>? response,
  }) async {
    final record = await _inner.resolveApproval(
      approvalId,
      decision,
      response: response,
    );
    if (!_resolved.isClosed) {
      _resolved.add(record);
    }
    return record;
  }

  @override
  Future<List<ToolApprovalRecord>> listPending({
    String? sessionId,
    String? runId,
  }) => _inner.listPending(sessionId: sessionId, runId: runId);

  Future<bool> _hasGrant(ToolApprovalRequest request) async {
    final store = _store;
    if (store == null) return false;
    try {
      return await store.hasSessionToolGrant(
        sessionId: request.sessionId,
        toolName: request.toolName,
      );
    } on Object {
      // Fail open to the blocking controller: an unreadable grant store must
      // not skip the user prompt.
      return false;
    }
  }

  Future<void> dispose() async {
    await _requested.close();
    await _resolved.close();
  }
}

// --- BillFlow Tools (read-only, no approval required) ---

class GetBillsTool implements Tool {
  GetBillsTool(this._ref);

  final Ref _ref;

  @override
  String get name => 'get_bills';

  @override
  String get description =>
      'Get all bills for the current user. Returns a list of bills with biller name, amount, due date, and status.';

  @override
  Map<String, Object?> get parametersSchema => const {
    'type': 'object',
    'properties': {},
    'additionalProperties': false,
  };

  @override
  Future<ToolResult> execute(
    Map<String, Object?> arguments,
    ToolExecutionContext context,
  ) async {
    try {
      final billsAsync = _ref.read(billsProvider);
      final bills = billsAsync.value ?? [];

      if (bills.isEmpty) {
        return const ToolResult(content: 'Henüz fatura bulunmamaktadır.');
      }

      final buffer = StringBuffer();
      buffer.writeln('Faturalar:');
      buffer.writeln('---');

      for (final bill in bills) {
        final status = bill.status == 'paid' ? 'Ödendi' : 'Bekliyor';
        buffer.writeln(
          '• ${bill.billerName} - ₺${bill.amount.toStringAsFixed(2)} - Son ödeme: ${bill.dueDate.day}/${bill.dueDate.month}/${bill.dueDate.year} - Durum: $status',
        );
      }

      buffer.writeln('---');
      buffer.writeln(
        'Toplam: ${bills.length} fatura, ₺${bills.fold<double>(0, (sum, b) => sum + b.amount).toStringAsFixed(2)}',
      );

      return ToolResult(content: buffer.toString());
    } catch (e) {
      return ToolResult(
        content: 'Faturalar yüklenirken hata: $e',
        isError: true,
      );
    }
  }
}

class GetSubscriptionsTool implements Tool {
  GetSubscriptionsTool(this._ref);

  final Ref _ref;

  @override
  String get name => 'get_subscriptions';

  @override
  String get description =>
      'Get all active subscriptions for the current user. Returns subscription name, amount, billing cycle, and next payment date.';

  @override
  Map<String, Object?> get parametersSchema => const {
    'type': 'object',
    'properties': {},
    'additionalProperties': false,
  };

  @override
  Future<ToolResult> execute(
    Map<String, Object?> arguments,
    ToolExecutionContext context,
  ) async {
    try {
      final subsAsync = _ref.read(subscriptionsProvider);
      final subs = subsAsync.value ?? [];

      if (subs.isEmpty) {
        return const ToolResult(content: 'Henüz abonelik bulunmamaktadır.');
      }

      final buffer = StringBuffer();
      buffer.writeln('Aktif Abonelikler:');
      buffer.writeln('---');

      for (final sub in subs) {
        final cycle = sub.billingCycle == 'monthly'
            ? 'Aylık'
            : sub.billingCycle == 'yearly'
            ? 'Yıllık'
            : 'Haftalık';
        buffer.writeln(
          '• ${sub.serviceName} - ₺${sub.amount.toStringAsFixed(2)} ($cycle) - Sonraki ödeme: ${sub.nextBillingDate.day}/${sub.nextBillingDate.month}/${sub.nextBillingDate.year}',
        );
      }

      buffer.writeln('---');
      buffer.writeln(
        'Toplam: ${subs.length} abonelik, Aylık ₺${_calculateMonthlyTotal(subs).toStringAsFixed(2)}',
      );

      return ToolResult(content: buffer.toString());
    } catch (e) {
      return ToolResult(
        content: 'Abonelikler yüklenirken hata: $e',
        isError: true,
      );
    }
  }

  double _calculateMonthlyTotal(List<dynamic> subs) {
    double total = 0;
    for (final sub in subs) {
      switch (sub.billingCycle) {
        case 'monthly':
          total += sub.amount;
          break;
        case 'yearly':
          total += sub.amount / 12;
          break;
        case 'weekly':
          total += sub.amount * 4;
          break;
      }
    }
    return total;
  }
}

class GetBudgetTool implements Tool {
  GetBudgetTool(this._ref);

  final Ref _ref;

  @override
  String get name => 'get_budget';

  @override
  String get description =>
      'Get budget summary for the current month. Shows spending vs budget limits for each category.';

  @override
  Map<String, Object?> get parametersSchema => const {
    'type': 'object',
    'properties': {},
    'additionalProperties': false,
  };

  @override
  Future<ToolResult> execute(
    Map<String, Object?> arguments,
    ToolExecutionContext context,
  ) async {
    try {
      final budgetsAsync = _ref.read(budgetsProvider);
      final billsAsync = _ref.read(billsProvider);
      final budgets = budgetsAsync.value ?? [];
      final bills = billsAsync.value ?? [];

      final now = DateTime.now();
      final currentMonthBills = bills.where((b) {
        return b.dueDate.month == now.month &&
            b.dueDate.year == now.year &&
            b.status != 'paid';
      }).toList();

      if (budgets.isEmpty) {
        return const ToolResult(content: 'Bütçe verisi bulunmamaktadır.');
      }

      final buffer = StringBuffer();
      buffer.writeln('Bütçe Özeti (${now.month}/${now.year}):');
      buffer.writeln('---');

      for (final budget in budgets) {
        final spent = currentMonthBills
            .where((b) => b.category == budget.category)
            .fold<double>(0, (sum, b) => sum + b.amount);
        final percentage = budget.monthlyLimit > 0
            ? ((spent / budget.monthlyLimit) * 100).toStringAsFixed(0)
            : '0';
        final status = spent > budget.monthlyLimit
            ? 'Aşıldı'
            : 'Kontrol altında';
        buffer.writeln(
          '• ${budget.category}: ₺${spent.toStringAsFixed(0)} / ₺${budget.monthlyLimit.toStringAsFixed(0)} (%$percentage) - $status',
        );
      }

      return ToolResult(content: buffer.toString());
    } catch (e) {
      return ToolResult(
        content: 'Bütçe verisi yüklenirken hata: $e',
        isError: true,
      );
    }
  }
}

class AnalyzeSpendingTool implements Tool {
  AnalyzeSpendingTool(this._ref);

  final Ref _ref;

  @override
  String get name => 'analyze_spending';

  @override
  String get description =>
      'Analyze spending patterns for a given month. Returns total spent and spending by category.';

  @override
  Map<String, Object?> get parametersSchema => const {
    'type': 'object',
    'properties': {
      'month': {
        'type': 'string',
        'description':
            'Month in YYYY-MM format (e.g. "2026-07"). Defaults to current month.',
      },
    },
    'additionalProperties': false,
  };

  @override
  Future<ToolResult> execute(
    Map<String, Object?> arguments,
    ToolExecutionContext context,
  ) async {
    try {
      final monthStr = arguments['month'] as String?;
      final now = DateTime.now();
      final targetMonth = monthStr != null
          ? DateTime(
              int.parse(monthStr.split('-')[0]),
              int.parse(monthStr.split('-')[1]),
            )
          : now;

      final billsAsync = _ref.read(billsProvider);
      final bills = billsAsync.value ?? [];

      final monthBills = bills.where((b) {
        return b.dueDate.month == targetMonth.month &&
            b.dueDate.year == targetMonth.year;
      }).toList();

      final totalSpent = monthBills.fold<double>(0, (sum, b) => sum + b.amount);

      final buffer = StringBuffer();
      buffer.writeln(
        'Harcama Analizi (${targetMonth.month}/${targetMonth.year}):',
      );
      buffer.writeln('---');
      buffer.writeln('Toplam Harcama: ₺${totalSpent.toStringAsFixed(2)}');
      buffer.writeln('');

      final categoryMap = <String, double>{};
      for (final bill in monthBills) {
        categoryMap[bill.category] =
            (categoryMap[bill.category] ?? 0) + bill.amount;
      }

      buffer.writeln('Kategorilere Göre:');
      categoryMap.entries.toList().sort((a, b) => b.value.compareTo(a.value));
      for (final entry in categoryMap.entries) {
        final pct = totalSpent > 0
            ? ((entry.value / totalSpent) * 100).toStringAsFixed(0)
            : '0';
        buffer.writeln(
          '• ${entry.key}: ₺${entry.value.toStringAsFixed(2)} (%$pct)',
        );
      }

      return ToolResult(content: buffer.toString());
    } catch (e) {
      return ToolResult(
        content: 'Harcama analizi yapılırken hata: $e',
        isError: true,
      );
    }
  }
}

class GetBillSummaryTool implements Tool {
  GetBillSummaryTool(this._ref);

  final Ref _ref;

  @override
  String get name => 'get_bill_summary';

  @override
  String get description =>
      'Get a comprehensive summary of all bills and subscriptions. Includes total monthly obligations, upcoming due dates, and spending overview.';

  @override
  Map<String, Object?> get parametersSchema => const {
    'type': 'object',
    'properties': {},
    'additionalProperties': false,
  };

  @override
  Future<ToolResult> execute(
    Map<String, Object?> arguments,
    ToolExecutionContext context,
  ) async {
    try {
      final billsAsync = _ref.read(billsProvider);
      final subsAsync = _ref.read(subscriptionsProvider);
      final bills = billsAsync.value ?? [];
      final subs = subsAsync.value ?? [];

      final now = DateTime.now();
      final unpaidBills = bills.where((b) => b.status != 'paid').toList();
      final monthlySubTotal = _calculateMonthlyTotal(subs);

      final totalObligations =
          unpaidBills.fold<double>(0, (sum, b) => sum + b.amount) +
          monthlySubTotal;

      final buffer = StringBuffer();
      buffer.writeln('Finansal Özet:');
      buffer.writeln('---');
      buffer.writeln(
        'Toplam Yükümlülük: ₺${totalObligations.toStringAsFixed(2)}',
      );
      buffer.writeln(
        'Ödenmemiş Fatura: ${unpaidBills.length} adet, ₺${unpaidBills.fold<double>(0, (sum, b) => sum + b.amount).toStringAsFixed(2)}',
      );
      buffer.writeln(
        'Aylık Abonelik: ${subs.length} adet, ₺${monthlySubTotal.toStringAsFixed(2)}',
      );
      buffer.writeln('');

      final upcoming = unpaidBills.where((b) => b.dueDate.isAfter(now)).toList()
        ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

      if (upcoming.isNotEmpty) {
        buffer.writeln('Yaklaşan Ödemeler:');
        for (final bill in upcoming.take(5)) {
          final daysLeft = bill.dueDate.difference(now).inDays;
          buffer.writeln(
            '• ${bill.billerName} - ₺${bill.amount.toStringAsFixed(2)} - $daysLeft gün kaldı',
          );
        }
      }

      return ToolResult(content: buffer.toString());
    } catch (e) {
      return ToolResult(content: 'Özet yüklenirken hata: $e', isError: true);
    }
  }

  double _calculateMonthlyTotal(List<dynamic> subs) {
    double total = 0;
    for (final sub in subs) {
      switch (sub.billingCycle) {
        case 'monthly':
          total += sub.amount;
          break;
        case 'yearly':
          total += sub.amount / 12;
          break;
        case 'weekly':
          total += sub.amount * 4;
          break;
      }
    }
    return total;
  }
}

// --- Agent Service ---

final class AssistantAgentServices {
  AssistantAgentServices({
    required this.controller,
    required this.store,
    required this.interactions,
    required this.backgroundAgents,
    required this.workflowRuntime,
    required this.modelCatalog,
    required this.provider,
    required this.skillCatalogue,
    required this.approvals,
    required this.ready,
  });

  final AgentHarnessController controller;
  final FirestoreAgentStore store;
  final InMemoryUserInteractionController interactions;
  final BackgroundAgentRunner backgroundAgents;
  final DefaultWorkflowRuntime workflowRuntime;
  final ModelCatalog modelCatalog;
  final BaseModelProvider provider;
  final String skillCatalogue;

  /// Policy-gated tool approval: read-only tools auto-approve, consequential
  /// tools (subagent/workflow/external/mutating) block until the host resolves
  /// them via [BillFlowToolApprovalController.onRequested] / [resolveApproval].
  final BillFlowToolApprovalController approvals;

  final Future<void> ready;

  Future<void> dispose() async {
    controller.dispose();
    await approvals.dispose();
    await interactions.close();
    await backgroundAgents.dispose();
    await workflowRuntime.dispose();
    await provider.close();
    // Last: drain any buffered agent events (terminal events like
    // AgentRunCancelled emitted while the components above unwound) so no run
    // record is left incomplete once this store is gone.
    await store.close();
  }
}

AssistantAgentServices createAssistantAgentServices(Ref ref, String uid) {
  final store = FirestoreAgentStore(uid: uid);

  // The OpenRouter API key never lives in the Flutter bundle. By default the
  // provider goes through the authenticated `openRouterProxy` Cloud Function,
  // which holds the key in its runtime environment / Secret Manager.
  AiConfig.ensureConfigured();
  final baseUri = AiConfig.proxyEnabled
      ? AiConfig.proxyBaseUri
      : Uri.parse('https://openrouter.ai/api/v1');
  final transport = AiConfig.proxyEnabled
      ? FirebaseOpenRouterProxyTransport(idTokenProvider: firebaseIdTokenForAi)
      : OpenRouterDeepInfraTransport();

  final provider = OpenAiCompatibleModelProvider(
    config: OpenAiCompatibleConfig(
      // When proxying, the client sends no API key at all; the transport
      // replaces the Authorization header with a Firebase ID token instead.
      apiKey: AiConfig.proxyEnabled ? '' : AiConfig.openRouterApiKey,
      baseUri: baseUri,
      providerId: AiConfig.proxyEnabled ? 'openrouter-proxy' : 'openrouter',
      timeout: const Duration(minutes: 2),
      defaultHeaders: const {
        'HTTP-Referer': 'https://billflow.app',
        'X-Title': 'BillFlow',
      },
    ),
    transport: transport,
  );

  final interactions = InMemoryUserInteractionController();
  final workflowStore = InMemoryWorkflowStore();
  final approvals = BillFlowToolApprovalController(store: store);
  final tools = ToolRegistry();
  final skills = MapSkillRegistry(_financialSkills);

  tools.register(GetBillsTool(ref));
  tools.register(GetSubscriptionsTool(ref));
  tools.register(GetBudgetTool(ref));
  tools.register(AnalyzeSpendingTool(ref));
  tools.register(GetBillSummaryTool(ref));

  late final SingleAgentRuntime runtime;

  SubagentRunner newSubagentRunner() => SubagentRunner(
    store: store,
    runtimeFactory: () => runtime,
    toolResolver: tools,
    budget: const SubagentBudget(maxConcurrent: 3, maxTotalSubagents: 8),
  );

  final workflowAgentExecutor = SubagentWorkflowAgentExecutor(
    subagents: newSubagentRunner,
  );
  final workflowRuntime = DefaultWorkflowRuntime(
    store: workflowStore,
    nodeExecutor: DefaultWorkflowNodeExecutor(
      agentExecutor: workflowAgentExecutor,
      toolResolver: tools,
      idGenerator: SequentialIdGenerator(prefix: 'bf_workflow'),
      toolApprovalController: approvals,
      sessionStore: store,
    ),
    clock: const SystemClock(),
    idGenerator: SequentialIdGenerator(prefix: 'bf_workflow'),
  );
  final templates = MapWorkflowTemplateRegistry([_monthlyFinancialReview]);
  tools.register(
    SpawnWorkflowTool(
      workflowRuntime: workflowRuntime,
      workflowStore: workflowStore,
      templateRegistry: templates,
    ),
  );

  final backgroundAgents = BackgroundAgentRunner(
    store: store,
    newRunner: newSubagentRunner,
    runtimeFactory: () => runtime,
    clock: const SystemClock(),
    idGenerator: SequentialIdGenerator(prefix: 'bf_background'),
    maxLiveChildren: 4,
  );

  for (final tool in harnessTools(
    subagents: backgroundAgents,
    skills: skills,
    interactions: interactions,
    permissionModes: store,
  )) {
    tools.register(tool);
  }

  runtime = SingleAgentRuntime(
    modelProvider: provider,
    store: store,
    toolResolver: tools,
    clock: const SystemClock(),
    idGenerator: SequentialIdGenerator(prefix: 'bf'),
    defaultModelId: AiConfig.defaultModel,
    toolApprovalController: approvals,
    sessionTitleGenerator: ModelSessionTitleGenerator(
      provider,
      reasoningEffort: ModelReasoningEffort.none,
    ),
  );

  final controller = AgentHarnessController(
    runtime: runtime,
    store: store,
    // No approvalGateCallback: the blanket auto-approve was the root issue.
    // Tool approval now flows through [BillFlowToolApprovalController]:
    // read-only tools are auto-approved there, and consequential tools
    // (spawn_agent, spawn_workflow, any future external/data-mutating tool)
    // block the runtime until the provider surfaces the pending request and
    // the user confirms.
  );

  final services = AssistantAgentServices(
    controller: controller,
    store: store,
    interactions: interactions,
    backgroundAgents: backgroundAgents,
    workflowRuntime: workflowRuntime,
    modelCatalog: provider,
    provider: provider,
    skillCatalogue: buildSkillCatalogue(skills),
    approvals: approvals,
    ready: controller.initialize(),
  );
  return services;
}

@Deprecated(
  'Use createAssistantAgentServices for the full harness composition.',
)
AgentHarnessController createAgentController(Ref ref) {
  throw StateError('createAgentController requires an authenticated UID');
}
