import 'dart:async';
import 'dart:convert';

import 'package:agent_harness_core/agent_harness_core.dart';
import 'package:agent_harness_flutter/agent_harness_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../shared/providers/providers.dart';
import '../../shared/services/agent_service.dart';
import 'models/chat_message_model.dart';

const String _systemPrompt = '''
Sen BillFlow'un yapay zeka asistanısın. Kullanıcının fatura, abonelik ve bütçe yönetimi konularında yardımcı oluyorsun.
Türkçe konuşuyorsun. Kullanıcının finansal durumunu anlamak için mevcut araçları kullan.
Verileri analiz ederek önerilerde bulun, bütçe tavsiyeleri ver ve ödeme hatırlatmaları yap.
Kısa ve net cevaplar ver. Gerektiğinde tablo ve listeleme kullan.
Alt ajan (spawn_agent) veya workflow (spawn_workflow) YALNIZCA kullanıcı açıkça istediğinde başlat: "subagent aç", "arka planda analiz et", "paralel çalıştır" gibi bir istek görmeden asla kullanma.
Normal sorularda tek ajan olarak çalış ve mevcut araçlarla (get_bill_summary, get_bills, get_subscriptions, get_budget, analyze_spending) doğrudan cevap ver.
Kullanıcıdan netleştirme gerektiğinde (belirsiz istek, birden fazla yorum, tercih sorusu) ASLA DÜZ METİN YAZMA. ZORUNLU: ask_user tool'unu kullan.
ask_user formatı:
  header: Kısa başlık (örn: "Abonelik Türü")
  question: Tek cümlelik soru (örn: "Hangi tür abonelik eklemek istiyorsunuz?")
  options: 2-4 nesne, her biri {label: "...", description: "..."} (örn: [{"label":"Video","description":"Netflix, YouTube"},{"label":"Müzik","description":"Spotify, Apple Music"}])
  multiSelect: false (tek seçim) veya true (çoklu seçim)
KULLANMA DURUMLARI:
  ✓ Kullanıcı birden fazla seçenek belirttiğinde
  ✓ İstek belirsiz ve karar etkileyen bir ayrım olduğunda
  ✓ Tercih/tercihler sormak gerektiğinde
KULLANMA YASAK DURUMLARI:
  ✗ Kullanıcı zaten net bir istek belirttiğinde
  ✗ Tek bir açık yanıt varsa
  ✗ Sadece bilgi vermek/araç kullanmak yeterliyse
  ✗ Açık uçlu "ne düşünüyorsun?" türü sohbetlerde
Her soru için 2-4 kısa, ayrık seçenek sun. Kullanıcı yazmadan butona tıklayarak cevaplasın.
''';

/// A gated tool call waiting for explicit user confirmation before it can run.
///
/// Only consequential tools reach this state — read-only local financial
/// queries are auto-approved by policy inside [BillFlowToolApprovalController]
/// and never surface here.
@immutable
final class PendingToolApproval {
  const PendingToolApproval({
    required this.approvalId,
    required this.toolName,
    required this.arguments,
    required this.sessionId,
    required this.runId,
  });

  factory PendingToolApproval.fromRequest(ToolApprovalRequest request) {
    return PendingToolApproval(
      approvalId: request.id,
      toolName: request.toolName,
      arguments: _decodeArguments(request.argumentsJson),
      sessionId: request.sessionId,
      runId: request.runId,
    );
  }

  final String approvalId;
  final String toolName;
  final Map<String, Object?> arguments;
  final String sessionId;
  final String runId;

  /// True for subagent spawns ("spawn_agent") — the highest-risk gate, so the
  /// UI should give it the clearest warning.
  bool get isSubagentSpawn => toolName == 'spawn_agent';

  /// True for workflow spawns ("spawn_workflow").
  bool get isWorkflowSpawn => toolName == 'spawn_workflow';

  /// True for any multi-agent spawn (subagent or workflow).
  bool get isConsequentialSpawn => isSubagentSpawn || isWorkflowSpawn;

  /// Short human label for activity/UI rendering.
  String get label => switch (toolName) {
    'spawn_agent' => 'Alt ajan başlat',
    'spawn_workflow' => 'Workflow çalıştır',
    'permission_mode' => 'İzin modunu değiştir',
    _ => toolName,
  };
}

Map<String, Object?> _decodeArguments(String argumentsJson) {
  try {
    final decoded = jsonDecode(argumentsJson);
    if (decoded is Map) {
      return decoded.map((key, value) => MapEntry(key.toString(), value));
    }
  } on Object {
    // Best-effort: a malformed payload still surfaces, just without args.
  }
  return const {};
}

class AiAssistantNotifier
    extends StateNotifier<AsyncValue<List<ChatMessageModel>>> {
  final AssistantAgentServices? _services;
  late final void Function() _controllerListener;
  StreamSubscription<UserQuestion>? _questionSubscription;
  StreamSubscription<AgentEvent>? _backgroundSubscription;
  StreamSubscription? _workflowSubscription;
  StreamSubscription<ToolApprovalRequest>? _approvalRequestedSubscription;
  StreamSubscription<ToolApprovalRecord>? _approvalResolvedSubscription;
  final List<UserQuestion> _pendingQuestions = [];
  final List<String> _activity = [];
  final List<String> _queuedPrompts = [];
  bool _drainingQueue = false;
  bool _backgroundRunActive = false;
  bool _sendInProgress = false;
  Timer? _subagentTicker;
  String? _lastPrompt;
  bool _isListening = false;
  PendingToolApproval? _pendingApproval;

  /// True while a stop request waits for the current run's AgentRunStarted
  /// event: the controller's `currentRunId` is null until then and its
  /// `cancelRun()` is a silent no-op in that window. The controller listener
  /// delivers the pending cancel the moment the run starts. Cleared on new
  /// sends and on terminal/session cleanup so it can never cancel a later run.
  bool _cancelPending = false;

  AiAssistantNotifier(this._services) : super(const AsyncValue.data([])) {
    _startListening();
  }

  String? get lastPrompt => _lastPrompt;
  AssistantAgentServices? get services => _services;
  List<UserQuestion> get pendingQuestions =>
      List.unmodifiable(_pendingQuestions);
  List<String> get activity => List.unmodifiable(_activity);

  /// The consequential tool call awaiting explicit user confirmation, if any.
  ///
  /// Null while no gated tool is pending (read-only financial queries are
  /// auto-approved and never set this). The screen renders a confirmation
  /// prompt from this and calls [approveApproval] / [rejectApproval].
  PendingToolApproval? get pendingApproval => _pendingApproval;

  /// True while the model waits on a gated tool approval.
  bool get isAwaitingApproval => _pendingApproval != null;

  /// Prompts the user typed while a run was active. Auto-sent when the active
  /// run finishes — never dropped.
  int get queuedCount => _queuedPrompts.length;

  /// True while the harness runs an auto-continued PARENT run in this session
  /// (started after a subagent result lands, see BackgroundAgentRunner
  /// `_maybeAutoContinue`). Its events do not reach AgentHarnessController, so
  /// without this flag the run would be invisible: no stop button, and a new
  /// send would fail with "Session already has an active run".
  bool get isBackgroundRunActive => _backgroundRunActive;

  /// True while the model is waiting for user approval on a consequential tool.
  /// This is distinct from [isAwaitingApproval] which tracks the pendingApproval
  /// gate; this flag tracks whether the parent run is paused waiting for a
  /// subagent/workflow result that requires user confirmation.
  bool get isAwaitingSubagentResult => _pendingApproval != null && _pendingApproval!.isConsequentialSpawn;

  /// Background subagents still running in this conversation (for the live
  /// "N alt ajan çalışıyor" indicator). Refreshed by a 1s ticker while any
  /// child is in flight.
  List<BackgroundAgentStatus> get activeSubagents {
    final sessionId = _controller?.currentSessionId;
    if (sessionId == null) return const [];
    final services = _services;
    if (services == null) return const [];
    return services.backgroundAgents
        .list(rootSessionId: sessionId)
        .where((s) => s.state == BackgroundAgentState.running)
        .toList(growable: false);
  }

  /// True if the last subagent/run failed and we should offer a fallback
  /// (direct analysis without subagents) to the user.
  bool get hadFailedSubagent => _hadFailedSubagent;
  bool _hadFailedSubagent = false;

  /// Reset the failed subagent flag after it's been used to show a fallback offer.
  void _clearFailedSubagentFlag() {
    _hadFailedSubagent = false;
  }

  AgentHarnessController? get _controller => _services?.controller;

  void _startListening() {
    if (_isListening) return;
    _isListening = true;

    final controller = _controller;
    final services = _services;
    if (controller == null || services == null) return;

    _controllerListener = () {
      final controller = _controller;
      if (controller != null && _cancelPending) {
        if (controller.currentRunId != null) {
          // A stop landed before AgentRunStarted: cancel now that the run has
          // a runId (the controller's cancelRun() is a no-op before then).
          _cancelPending = false;
          unawaited(controller.cancelRun());
        } else if (!controller.isProcessing) {
          // The run settled without ever starting (failed/rejected admission):
          // drop the stale latch so it cannot cancel a later run.
          _cancelPending = false;
        }
      }
      if (mounted) _syncMessages();
      _drainQueueIfIdle();
    };
    controller.addListener(_controllerListener);
    _questionSubscription = services.interactions.questions.listen((question) {
      if (!mounted) return;
      _pendingQuestions.removeWhere((item) => item.id == question.id);
      _pendingQuestions.add(question);
      _touchState();
    });
    _backgroundSubscription = services.backgroundAgents.events.listen((event) {
      _recordActivity('Alt ajan: ${_eventLabel(event)}');
      // AgentRun* on this stream are the auto-continued PARENT run the runner
      // starts to consume a subagent result (children's own runs never reach
      // it). Track it so the session stays "busy" for sends/drain and the stop
      // button stays visible until it really settles.
      switch (event) {
        case AgentRunStarted():
          _backgroundRunActive = true;
        case AgentRunCompleted() || AgentRunFailed() || AgentRunCancelled():
          _backgroundRunActive = false;
          _drainQueueIfIdle();
        default:
          break;
      }
      _touchState();
    });
    _workflowSubscription = services.workflowRuntime.events.listen((event) {
      _recordActivity('Workflow: ${event.runtimeType}');
    });
    _approvalRequestedSubscription = services.approvals.onRequested.listen((
      request,
    ) {
      if (!mounted) return;
      // Nested runs file approvals under the ROOT (user-facing) session; only
      // surface requests for the conversation currently on screen so a stale
      // prompt cannot appear after a session switch.
      if (_controller?.currentSessionId != request.sessionId) return;
      _pendingApproval = PendingToolApproval.fromRequest(request);
      _recordActivity('Onay bekleniyor: ${_pendingApproval!.label}');
      _touchState();
    });
    _approvalResolvedSubscription = services.approvals.onResolved.listen((
      record,
    ) {
      if (!mounted) return;
      if (_pendingApproval?.approvalId == record.id) {
        _pendingApproval = null;
        _touchState();
      }
    });
    _syncMessages();
  }

  String _eventLabel(AgentEvent event) {
    return switch (event) {
      SubagentCompleted(:final agentId, :final output) =>
        'Arka plan görevi tamamlandı: $agentId — ${_singleLine(output)}',
      SubagentFailed(:final agentId, :final errorMessage) =>
        '$agentId başarısız: ${_singleLine(errorMessage)}',
      AgentRunStarted() => 'çalışıyor',
      AgentRunCompleted() => 'tamamlandı',
      AgentRunFailed(:final errorMessage) =>
        'başarısız: ${_singleLine(errorMessage)}',
      AgentRunCancelled() => 'iptal edildi',
      _ => event.type,
    };
  }

  void _recordActivity(String item) {
    if (!mounted) return;
    _activity.add(item);
    if (_activity.length > 8) _activity.removeAt(0);
    _refreshSubagentTicker();
    _touchState();
    // Track if a subagent failed so we can offer a fallback
    if (item.contains('başarısız') || item.contains('failed')) {
      _hadFailedSubagent = true;
    }
  }

  String _singleLine(String value) {
    final normalized = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    return normalized.length <= 180
        ? normalized
        : '${normalized.substring(0, 180).trimRight()}…';
  }

  bool _hasRunningSubagents() {
    final services = _services;
    final sessionId = _controller?.currentSessionId;
    if (services == null || sessionId == null) return false;
    // Client-side watchdog: ignore entries stuck in 'running' for > 180s.
    // This is a fallback if the server-side watchdog in BackgroundAgentRunner
    // hasn't fired yet (it runs every 10s with 120s timeout).
    final cutoff = DateTime.now().toUtc().subtract(
      const Duration(seconds: 180),
    );
    return services.backgroundAgents
        .list(rootSessionId: sessionId)
        .any(
          (s) =>
              s.state == BackgroundAgentState.running &&
              s.startedAt.isAfter(cutoff),
        );
  }

  /// Drives the "N alt ajan çalışıyor · Xs" indicator: refreshes state every
  /// second while any background child is in flight so elapsed times update.
  void _refreshSubagentTicker() {
    final running = _hasRunningSubagents();
    if (running && _subagentTicker == null) {
      _subagentTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) {
          _subagentTicker?.cancel();
          _subagentTicker = null;
          return;
        }
        if (!_hasRunningSubagents()) {
          _subagentTicker?.cancel();
          _subagentTicker = null;
          return;
        }
        _touchState();
      });
    } else if (!running && _subagentTicker != null) {
      _subagentTicker?.cancel();
      _subagentTicker = null;
    }
  }

  void _syncMessages() {
    final controller = _controller;
    if (controller == null) return;
    final uiMessages = controller.messages;
    final chatMessages = <ChatMessageModel>[];

    for (final uiMsg in uiMessages) {
      if (uiMsg.isUser) {
        chatMessages.add(
          ChatMessageModel(
            text: uiMsg.text,
            isUser: true,
            timestamp: uiMsg.createdAt,
          ),
        );
      } else {
        final hasActiveToolCalls = uiMsg.toolCalls.any(
          (tc) => !tc.status.isTerminal,
        );

        chatMessages.add(
          ChatMessageModel(
            text: uiMsg.text,
            isUser: false,
            timestamp: uiMsg.createdAt,
            isStreaming:
                uiMsg.status == UiMessageStatus.streaming || hasActiveToolCalls,
            toolCalls: uiMsg.toolCalls.isNotEmpty ? uiMsg.toolCalls : null,
            errorMessage: uiMsg.status == UiMessageStatus.failed
                ? uiMsg.errorMessage
                : null,
            thinking: uiMsg.thinking.isNotEmpty ? uiMsg.thinking : null,
          ),
        );
      }
    }

    state = AsyncValue.data(chatMessages);
    _refreshSubagentTicker();
  }

  Future<void> sendMessage(String prompt) async {
    final trimmed = prompt.trim();
    if (trimmed.isEmpty) return;
    _lastPrompt = trimmed;

    // A new user send supersedes any stale pending cancel from a previous turn.
    // Reset here (before any await) so a stop tapped while this send is still
    // setting up is not silently dropped by _sendNow.
    _cancelPending = false;

    final services = _services;
    if (services == null) {
      state = AsyncValue.data([
        ...state.value ?? [],
        ChatMessageModel(
          text: 'AI asistanı için aktif bir kullanıcı oturumu gerekli.',
          isUser: false,
          timestamp: DateTime.now(),
          errorMessage: 'Oturum bulunamadı.',
        ),
      ]);
      return;
    }

    // Proactively clear any stuck run from a previous turn before checking
    // queue conditions. This prevents stale store state from incorrectly
    // queueing new messages when the in-memory flags show idle.
    // Only await if there's a session to avoid unnecessary microtask yield.
    final controller = _controller;
    final sessionId = controller?.currentSessionId;
    if (sessionId != null) {
      await _clearStuckRun();
    }

    // The input is always usable: while a run is active, the message is queued
    // and auto-sent the moment the run finishes (never starts a second run).
    if (controller != null &&
        (controller.isProcessing || _backgroundRunActive)) {
      _queuedPrompts.add(trimmed);
      _appendUserBubble(trimmed);
      _touchState();
      return;
    }

    // Extra guard: check the store directly for any active run that in-memory
    // flags might not yet reflect (e.g. an auto-continued run started by
    // BackgroundAgentRunner). This closes the race between flag updates and
    // store state. Now runs after _clearStuckRun() so stale runs don't cause
    // false positives.
    if (sessionId != null) {
      try {
        final activeRun = await services.store.getActiveRun(sessionId);
        if (activeRun != null) {
          _queuedPrompts.add(trimmed);
          _appendUserBubble(trimmed);
          _touchState();
          return;
        }
      } on Object {
        // If the store is unavailable, fall through to _sendNow which has
        // its own stuck-run clearing logic.
      }
    }

    await _sendNow(trimmed, userAlreadyShown: false);
  }

  void _appendUserBubble(String prompt) {
    final userMessage = ChatMessageModel(
      text: prompt,
      isUser: true,
      timestamp: DateTime.now(),
    );
    state = AsyncValue.data([...state.value ?? [], userMessage]);
  }

  void _drainQueueIfIdle() {
    final controller = _controller;
    if (controller == null || controller.isProcessing) return;
    if (_backgroundRunActive) return;
    if (_drainingQueue) return;
    if (_sendInProgress) return;
    if (_queuedPrompts.isEmpty) return;
    // Guarded: the controller's isProcessing only flips inside sendMessage, but
    // the run's terminal events notify several times in a row — without this an
    // extra notify would start a second send in the same microtask window.
    _drainingQueue = true;
    final next = _queuedPrompts.removeAt(0);
    unawaited(
      _sendNow(next, userAlreadyShown: true).whenComplete(() {
        _drainingQueue = false;
        _drainQueueIfIdle();
      }),
    );
  }

  Future<void> _sendNow(String prompt, {required bool userAlreadyShown}) async {
    final services = _services;
    if (services == null) return;

    // Capture the session ID at the start of the send. If the session is
    // switched (new conversation) while this send is in-flight, abort silently
    // to avoid writing the message into the new session.
    final runSessionId = services.controller.currentSessionId;

    _sendInProgress = true;

    // A genuinely new run started: any prior pending approval is dead.
    _pendingApproval = null;

    if (!userAlreadyShown) {
      _appendUserBubble(prompt);
    }

    final aiPlaceholder = ChatMessageModel(
      text: '',
      isUser: false,
      timestamp: DateTime.now(),
      isStreaming: true,
    );

    state = AsyncValue.data([...state.value ?? [], aiPlaceholder]);

    try {
      await services.ready;

      // Proactively clear any stuck run from a previous failed attempt before
      // starting a new run. This handles the case where a previous run errored
      // but the store still has an active run with non-terminal status.
      await _clearStuckRun();

      // Abort if the session was switched (e.g., "Yeni konuşma") while this
      // send was in-flight. The queue has already been cleared by createSession().
      if (services.controller.currentSessionId != runSessionId) {
        return;
      }

      // The user is speaking: restore the auto-continue allowance so a
      // machine-driven follow-up chain cannot span this turn.
      final sessionId = services.controller.currentSessionId;
      if (sessionId != null && !userAlreadyShown) {
        services.backgroundAgents.resetAutoContinue(sessionId);
      }
      await services.controller.sendMessage(
        prompt,
        systemPrompt: '$_systemPrompt\n${services.skillCatalogue}',
        modelId: services.controller.currentSession?.selectedModelId,
      );
      _syncMessages();
    } catch (e, stackTrace) {
      debugPrint('AI Assistant error: $e');
      debugPrint('AI Assistant stack trace: $stackTrace');
      final updatedList = [...state.value!];
      String userMessage;
      final errorString = e.toString();
      if (errorString.contains('Failed to fetch') ||
          errorString.contains('ClientException') ||
          errorString.contains('SocketException') ||
          errorString.contains('HttpException')) {
        userMessage =
            'AI asistanına bağlanılamıyor. Lütfen internet bağlantınızı kontrol edin ve tekrar deneyin.';
      } else if (errorString.contains('401') ||
          errorString.contains('unauthenticated') ||
          errorString.contains('Authentication required') ||
          errorString.contains('Invalid Firebase token')) {
        userMessage =
            'Oturum süreniz dolmuş olabilir. Lütfen çıkıp tekrar giriş yapın.';
      } else if (errorString.contains('503') ||
          errorString.contains('AI proxy is not configured')) {
        userMessage =
            'AI servisi şu anda yapılandırılmamış. Lütfen yöneticiyle iletişime geçin.';
      } else if (errorString.contains('502') ||
          errorString.contains('Failed to reach the AI provider') ||
          errorString.contains('Upstream request timed out')) {
        userMessage =
            'AI sağlayıcısına ulaşılamıyor. Lütfen biraz bekleyip tekrar deneyin.';
      } else if (errorString.contains('400') ||
          errorString.contains('Unsupported field') ||
          errorString.contains('Unsupported path')) {
        userMessage =
            'Geçersiz istek formatı. Uygulama güncellemesi gerekebilir.';
      } else if (errorString.contains('Session already has an active run')) {
        userMessage =
            'Önceki istek hâlâ işleniyor. Lütfen bir saniye bekleyip tekrar deneyin.';
      } else {
        userMessage = kDebugMode
            ? 'AI Assistant error: $e'
            : 'Bilinmeyen bir hata oluştu. Lütfen tekrar deneyin.';
      }
      updatedList[updatedList.length - 1] = ChatMessageModel(
        text: '',
        isUser: false,
        timestamp: DateTime.now(),
        isStreaming: false,
        errorMessage: userMessage,
      );
      state = AsyncValue.data(updatedList);
    } finally {
      // Guarantee: always clear stuck runs so next send is never blocked
      await _clearStuckRun();
      _sendInProgress = false;
      // Drain any queued messages now that this send has finished.
      _drainQueueIfIdle();
    }
  }

  Future<void> retryLastMessage() async {
    final prompt = _lastPrompt;
    if (prompt != null) {
      // Clear any stuck run from the previous failed attempt
      await _clearStuckRun();
      await sendMessage(prompt);
    }
  }

  void clearMessages() {
    _lastPrompt = null;
    _queuedPrompts.clear();
    _backgroundRunActive = false;
    _cancelPending = false;
    _pendingApproval = null;
    state = const AsyncValue.data([]);
  }

  Future<void> cancelRun() async {
    final services = _services;
    if (services == null) return;
    final controller = _controller;

    // The controller's currentRunId is null until AgentRunStarted lands, so a
    // stop tapped in that gap would be silently dropped (its cancelRun() is a
    // no-op without a runId). Latch the request; when the run has already
    // started, cancel it right away, otherwise the controller listener delivers
    // the pending cancel as soon as the run starts.
    _cancelPending = true;
    if (controller?.currentRunId != null) {
      _cancelPending = false;
    }

    // A pending approval for the cancelled run dies with it; stop showing the
    // confirmation before the runtime's terminal cleanup broadcasts the cancel.
    _pendingApproval = null;
    _touchState();

    // Stops the active parent run (if any) — including the run token that
    // chains into background subagents via the spawn tools.
    if (controller != null) {
      await controller.cancelRun();
    }

    // Stops background subagents directly. This is the phase the controller's
    // _currentRunId is null for (spawn_agent returns immediately), so without
    // this the long-running children keep billing long after "stop" was hit.
    final sessionId = controller?.currentSessionId;
    if (sessionId != null) {
      await services.backgroundAgents.cancelAll(rootSessionId: sessionId);
      services.backgroundAgents.resetAutoContinue(sessionId);
    }

    // Stops any workflow the run started (spawn_workflow blocks the tool loop
    // until its nodes settle, so a cancelled parent needs this to unwind it).
    try {
      final active = await services.workflowRuntime.activeRuns();
      for (final snapshot in active) {
        await services.workflowRuntime.cancel(snapshot.workflowRunId);
      }
    } on Object catch (e) {
      debugPrint('AI Assistant workflow cancel error: $e');
    }

    // A cancelled run's store teardown is async: finishRun() lands after the
    // token trips. Wait for the session's run slot to actually free so a
    // queued/new message cannot race into "Session already has an active run".
    try {
      if (sessionId != null) {
        await _waitForSessionFree(sessionId);
      }
    } finally {
      // Final safety net: ensure any stuck run is cleared even if
      // _waitForSessionFree throws or times out.
      await _clearStuckRun();
    }
  }

  /// Polls the store until [sessionId] has no active run, bounded by a timeout
  /// so a model stream that refuses to abort degrades gracefully (the queue
  /// simply keeps waiting instead of erroring).
  Future<void> _waitForSessionFree(
    String sessionId, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final services = _services;
    if (services == null) return;
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      try {
        if (await services.store.getActiveRun(sessionId) == null) return;
      } on Object {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    // Timeout reached — attempt to clear any stuck run as a last resort
    await _clearStuckRun();
  }

  /// Clears any stuck/active run in the session store.
  ///
  /// This is called after errors (network failures, timeouts) where the
  /// runtime may have started a run but failed to clean it up via finishRun().
  /// It forces the active run to a terminal state so new runs can be admitted.
  Future<void> _clearStuckRun() async {
    final services = _services;
    if (services == null) return;
    final sessionId = services.controller.currentSessionId;
    if (sessionId == null) return;

    try {
      final activeRun = await services.store.getActiveRun(sessionId);
      if (activeRun != null && !activeRun.status.isTerminal) {
        debugPrint(
          '[AI] Clearing stuck run: ${activeRun.id} (status: ${activeRun.status})',
        );
        await services.store.finishRun(
          runId: activeRun.id,
          status: AgentRunStatus.failed,
          errorMessage: 'Stuck run cleared after previous error',
        );
        debugPrint('[AI] Stuck run cleared successfully');
      }
    } on Object catch (e) {
      debugPrint('[AI] Warning: Could not clear stuck run: $e');
      // Best effort - don't fail the user flow if cleanup fails
    }
  }

  Future<List<SessionSummary>> listSessions() async {
    final services = _services;
    if (services == null) return const [];
    await services.ready;
    return services.store.listSessions();
  }

  Future<void> createSession() async {
    final services = _services;
    if (services == null) return;
    await services.ready;
    // Clear queue and pending state BEFORE session switch to prevent
    // stale queued messages from draining into the new session.
    _queuedPrompts.clear();
    _pendingQuestions.clear();
    _backgroundRunActive = false;
    _cancelPending = false;
    _pendingApproval = null;
    await services.controller.createSession(
      title: 'Yeni konuşma',
      modelId: _defaultModelId,
    );
    // Ensure no stuck run from previous session
    await _clearStuckRun();
    _syncMessages();
  }

  Future<void> loadSession(String sessionId) async {
    final services = _services;
    if (services == null) return;
    // Clear queue and pending state BEFORE session switch to prevent
    // stale queued messages from draining into the loaded session.
    _queuedPrompts.clear();
    _pendingQuestions.clear();
    _backgroundRunActive = false;
    _cancelPending = false;
    _pendingApproval = null;
    await services.controller.loadSession(sessionId);
    // Ensure no stuck run when loading a session
    await _clearStuckRun();
    _syncMessages();
  }

  Future<void> answerQuestion(
    UserQuestion question,
    List<String> selectedLabels, {
    String? notes,
  }) async {
    final services = _services;
    if (services == null) return;
    await services.interactions.answer(
      question.id,
      selectedLabels,
      notes: notes,
    );
    _pendingQuestions.removeWhere((item) => item.id == question.id);
    _touchState();
  }

  Future<void> cancelQuestion(UserQuestion question) async {
    final services = _services;
    if (services == null) return;
    await services.interactions.cancel(
      question.id,
      reason: 'Kullanıcı iptal etti',
    );
    _pendingQuestions.removeWhere((item) => item.id == question.id);
    _touchState();
  }

  /// Approves the pending consequential tool call, allowing it to run exactly
  /// once. No-op when nothing is awaiting approval.
  Future<void> approveApproval() async {
    final pending = _pendingApproval;
    final services = _services;
    if (pending == null || services == null) return;
    _pendingApproval = null;
    _touchState();
    _recordActivity('Onaylandı: ${pending.label}');
    try {
      await services.approvals.resolveApproval(
        pending.approvalId,
        ToolApprovalDecision.approveOnce,
      );
    } on Object catch (e) {
      debugPrint('AI Assistant approval error: $e');
      _appendApprovalError('Onay işlenemedi. Lütfen tekrar deneyin.');
    }
  }

  /// Rejects the pending consequential tool call. The tool fails with a clear
  /// reason ("Kullanıcı onayı reddetti") and the run continues.
  Future<void> rejectApproval() async {
    final pending = _pendingApproval;
    final services = _services;
    if (pending == null || services == null) return;
    _pendingApproval = null;
    _touchState();
    _recordActivity('Reddedildi: ${pending.label}');
    try {
      await services.approvals.resolveApproval(
        pending.approvalId,
        ToolApprovalDecision.reject,
        response: const {'reason': 'Kullanıcı onayı reddetti'},
      );
    } on Object catch (e) {
      debugPrint('AI Assistant rejection error: $e');
      _appendApprovalError('Red işlenemedi. Lütfen tekrar deneyin.');
    }
  }

  /// Cancels the pending consequential tool call. The tool is marked
  /// cancelled and the run continues.
  Future<void> cancelPendingApproval() async {
    final pending = _pendingApproval;
    final services = _services;
    if (pending == null || services == null) return;
    _pendingApproval = null;
    _touchState();
    _recordActivity('İptal edildi: ${pending.label}');
    try {
      await services.approvals.resolveApproval(
        pending.approvalId,
        ToolApprovalDecision.cancel,
        response: const {'reason': 'Kullanıcı iptal etti'},
      );
    } on Object catch (e) {
      debugPrint('AI Assistant approval cancel error: $e');
      _appendApprovalError('İptal işlenemedi. Lütfen tekrar deneyin.');
    }
  }

  void _appendApprovalError(String message) {
    state = AsyncValue.data([
      ...state.value ?? [],
      ChatMessageModel(
        text: '',
        isUser: false,
        timestamp: DateTime.now(),
        errorMessage: message,
      ),
    ]);
  }

  Future<void> setPermissionMode(PermissionMode mode) async {
    final services = _services;
    final sessionId = services?.controller.currentSessionId;
    if (services == null || sessionId == null) return;
    await services.store.updateSessionPermissionMode(sessionId, mode);
    await services.controller.loadSession(sessionId);
    _syncMessages();
  }

  /// Offer direct analysis without subagents (fallback when a subagent failed).
  Future<void> tryDirectAnalysis() async {
    _hadFailedSubagent = false;
    _clearFailedSubagentFlag();
    _touchState();
  }

  Future<void> setReasoningEffort(ModelReasoningEffort? effort) async {
    final services = _services;
    final sessionId = services?.controller.currentSessionId;
    if (services == null || sessionId == null) return;
    await services.store.updateSessionReasoningEffort(sessionId, effort);
    await services.controller.loadSession(sessionId);
    _syncMessages();
  }

  Future<void> selectModel(String modelId) async {
    final services = _services;
    final sessionId = services?.controller.currentSessionId;
    if (services == null || sessionId == null) return;
    await services.store.updateSelectedModel(sessionId, modelId);
    await services.controller.loadSession(sessionId);
    _syncMessages();
  }

  Future<List<ModelDescriptor>> discoverModels() async {
    final catalog = _services?.modelCatalog;
    return catalog?.listModels() ?? const [];
  }

  void _touchState() {
    state = AsyncValue.data(
      List<ChatMessageModel>.from(state.value ?? const []),
    );
  }

  @override
  void dispose() {
    _subagentTicker?.cancel();
    _subagentTicker = null;
    final controller = _controller;
    if (controller != null && _isListening) {
      controller.removeListener(_controllerListener);
    }
    _questionSubscription?.cancel();
    _backgroundSubscription?.cancel();
    _workflowSubscription?.cancel();
    _approvalRequestedSubscription?.cancel();
    _approvalResolvedSubscription?.cancel();
    super.dispose();
  }
}

const _defaultModelId = 'deepseek/deepseek-v4-flash-0731';

final aiAssistantProvider =
    StateNotifierProvider<
      AiAssistantNotifier,
      AsyncValue<List<ChatMessageModel>>
    >((ref) {
      final services = ref.watch(agentControllerProvider);
      return AiAssistantNotifier(services);
    });
