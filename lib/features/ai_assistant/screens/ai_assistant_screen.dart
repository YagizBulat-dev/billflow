import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:agent_harness_core/agent_harness_core.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/providers/providers.dart';
import '../ai_assistant_provider.dart';
import '../models/chat_message_model.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/chat_input_bar.dart';
import '../widgets/typing_indicator.dart';
import '../widgets/suggested_prompt_chip.dart';

class AiAssistantScreen extends ConsumerStatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  ConsumerState<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends ConsumerState<AiAssistantScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _sendMessage(String text) {
    if (text.trim().isEmpty) return;
    _controller.clear();

    ref
        .read(aiAssistantProvider.notifier)
        .sendMessage(text)
        .then((_) {
          _scrollToBottom();
        })
        .catchError((error, stackTrace) {
          debugPrint('AI Assistant error: $error');
          debugPrint('AI Assistant stack trace: $stackTrace');
        });
  }

  void _retryLastMessage() {
    final lastPrompt = ref.read(aiAssistantProvider.notifier).lastPrompt;
    if (lastPrompt != null) {
      ref.read(aiAssistantProvider.notifier).retryLastMessage().then((_) {
        _scrollToBottom();
      });
    }
  }

  void _cancelStream() {
    ref.read(aiAssistantProvider.notifier).cancelRun();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = ref.watch(currentUserProvider).valueOrNull;
    final userName = (user?.displayName ?? 'Kullanıcı').split(' ').first;

    final chatState = ref.watch(aiAssistantProvider);
    final messages = chatState.valueOrNull ?? [];
    final isProcessing = messages.isNotEmpty && messages.last.isStreaming;
    final notifier = ref.read(aiAssistantProvider.notifier);
    // The long tail after spawn_agent is NOT tracked by the controller's run
    // stream, so "active work" also covers running background subagents — this
    // keeps the stop button (and the activity indicator) visible while they run.
    final activeSubagents = notifier.activeSubagents;
    final hasActiveWork =
        isProcessing ||
        activeSubagents.isNotEmpty ||
        notifier.isBackgroundRunActive;

    ref.listen(aiAssistantProvider, (previous, next) {
      final prevMessages = previous?.valueOrNull ?? [];
      final nextMessages = next.valueOrNull ?? [];
      if (prevMessages.length != nextMessages.length ||
          (nextMessages.isNotEmpty && nextMessages.last.isStreaming)) {
        _scrollToBottom();
      }
    });

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          children: [
            _buildToolbar(isDark, notifier),
            Expanded(
              child: Column(
                children: [
                  if (notifier.pendingQuestions.isNotEmpty)
                    _buildQuestions(notifier.pendingQuestions, isDark),
                  if (notifier.pendingApproval != null)
                    _ApprovalPanel(
                      pending: notifier.pendingApproval!,
                      onApprove: () => notifier.approveApproval(),
                      onReject: () => notifier.rejectApproval(),
                    ),
                  if (notifier.activity.isNotEmpty)
                    _ActivityPanel(items: notifier.activity, isDark: isDark),
                  if (activeSubagents.isNotEmpty)
                    _SubagentStatusPanel(
                      items: activeSubagents,
                      isDark: isDark,
                    ),
                  if (notifier.hadFailedSubagent) _FailedSubagentFallBack(
                      onTryDirect: () => notifier.tryDirectAnalysis(),
                      isDark: isDark),
                  Expanded(
                    child: messages.isEmpty
                        ? _buildGreeting(isDark, userName)
                        : _buildMessageList(messages),
                  ),
                ],
              ),
            ),
            ChatInputBar(
              isProcessing: hasActiveWork,
              queuedCount: notifier.queuedCount,
              controller: _controller,
              onSend: () {
                if (_controller.text.isNotEmpty) {
                  _sendMessage(_controller.text);
                }
              },
              onCancel: _cancelStream,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolbar(bool isDark, AiAssistantNotifier notifier) {
    final services = notifier.services;
    final session = services?.controller.currentSession;
    final foreground = isDark
        ? AppColors.onSurfaceDark
        : AppColors.onSurfaceLight;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      child: Row(
        children: [
          Icon(AppIcons.sparkles, size: 17, color: AppColors.aiAccent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              session?.title ?? 'AI Asistan',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: foreground,
              ),
            ),
          ),
          _ToolbarActionButton(
            icon: Icons.add_comment_outlined,
            tooltip: 'Yeni konuşma',
            isDark: isDark,
            onPressed: services == null ? null : () => notifier.createSession(),
          ),
          const SizedBox(width: 6),
          _ToolbarActionButton(
            icon: Icons.history_rounded,
            tooltip: 'Konuşmalar',
            isDark: isDark,
            onPressed: services == null ? null : () => _showSessions(notifier),
          ),
        ],
      ),
    );
  }

  Future<void> _showSessions(AiAssistantNotifier notifier) async {
    final sessions = await notifier.listSessions();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Konuşmalar'),
        content: SizedBox(
          width: 420,
          height: 360,
          child: sessions.isEmpty
              ? const Center(child: Text('Henüz konuşma yok.'))
              : ListView.separated(
                  itemCount: sessions.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, index) {
                    final session = sessions[index];
                    return ListTile(
                      leading: const Icon(Icons.chat_bubble_outline),
                      title: Text(session.title ?? 'Adsız konuşma'),
                      subtitle: Text('${session.messageCount} mesaj'),
                      onTap: () {
                        Navigator.pop(dialogContext);
                        notifier.loadSession(session.id);
                      },
                    );
                  },
                ),
        ),
      ),
    );
  }

  Widget _buildQuestions(List<UserQuestion> questions, bool isDark) {
    return Column(
      children: questions
          .map(
            (question) => _QuestionCard(
              question: question,
              isDark: isDark,
              onAnswer: (labels) => ref
                  .read(aiAssistantProvider.notifier)
                  .answerQuestion(question, labels),
              onCancel: () => ref
                  .read(aiAssistantProvider.notifier)
                  .cancelQuestion(question),
            ),
          )
          .toList(growable: false),
    );
  }

  Widget _buildMessageList(List<ChatMessageModel> messages) {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(32),
      itemCount: messages.length + 1,
      itemBuilder: (context, index) {
        if (index == messages.length) {
          return const SizedBox(height: 8);
        }

        final msg = messages[index];

        if (msg.isStreaming && msg.text.isEmpty) {
          return const TypingIndicator();
        }

        if (msg.errorMessage != null) {
          return _buildErrorBubble(msg.errorMessage!);
        }

        return ChatBubble(
          isUser: msg.isUser,
          text: msg.text,
          isStreaming: msg.isStreaming,
          toolCalls: msg.toolCalls,
          thinking: msg.thinking,
        );
      },
    );
  }

  Widget _buildErrorBubble(String message) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.errorDark.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.error_outline,
              color: AppColors.errorDark,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.errorDark.withValues(alpha: 0.08),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(4),
                  topRight: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(16),
                ),
                border: Border.all(
                  color: AppColors.errorDark.withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: AppColors.errorDark,
                    ),
                  ),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: _retryLastMessage,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.refresh,
                          size: 14,
                          color: AppColors.errorDark,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Tekrar Dene',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color:
                                Theme.of(context).brightness == Brightness.dark
                                ? AppColors.onSurfaceDark
                                : AppColors.onSurfaceLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGreeting(bool isDark, String userName) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: AppColors.aiAccent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(
            AppIcons.sparkles,
            color: AppColors.aiAccent,
            size: 32,
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Merhaba $userName,',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            color: isDark ? AppColors.onSurfaceDark : AppColors.onSurfaceLight,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'finansmanınla ilgili ne öğrenmek istersin?',
          style: TextStyle(
            fontSize: 16,
            color: isDark
                ? AppColors.onSurfaceVariantDark
                : AppColors.onSurfaceVariantLight,
          ),
        ),
        const SizedBox(height: 32),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.center,
          children: [
            SuggestedPromptChip(
              label: 'Bu ay ne kadar harcadım?',
              onTap: () => _sendMessage('Bu ay ne kadar harcadım?'),
            ),
            SuggestedPromptChip(
              label: 'Hangi aboneliği iptal etmeliyim?',
              onTap: () => _sendMessage('Hangi aboneliği iptal etmeliyim?'),
            ),
            SuggestedPromptChip(
              label: 'Tasarruf önerileri ver',
              onTap: () => _sendMessage('Tasarruf önerileri ver'),
            ),
          ],
        ),
      ],
    );
  }
}

class _QuestionCard extends StatefulWidget {
  const _QuestionCard({
    required this.question,
    required this.isDark,
    required this.onAnswer,
    required this.onCancel,
  });

  final UserQuestion question;
  final bool isDark;
  final ValueChanged<List<String>> onAnswer;
  final VoidCallback onCancel;

  @override
  State<_QuestionCard> createState() => _QuestionCardState();
}

class _ActivityPanel extends StatefulWidget {
  const _ActivityPanel({required this.items, required this.isDark});

  final List<String> items;
  final bool isDark;

  @override
  State<_ActivityPanel> createState() => _ActivityPanelState();
}

class _ActivityPanelState extends State<_ActivityPanel> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final muted = widget.isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.onSurfaceVariantLight;
    return Container(
      margin: const EdgeInsets.fromLTRB(24, 4, 24, 8),
      decoration: BoxDecoration(
        color: widget.isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: widget.isDark
              ? AppColors.cardBorderDark
              : AppColors.cardBorderLight,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _expanded = !_expanded),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.account_tree_outlined,
                    size: 16,
                    color: AppColors.aiAccent,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Agent aktivitesi',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: muted,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    size: 16,
                    color: muted,
                  ),
                ],
              ),
              if (_expanded) ...[
                const SizedBox(height: 8),
                for (final item in widget.items.reversed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      item,
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SubagentStatusPanel extends StatelessWidget {
  const _SubagentStatusPanel({required this.items, required this.isDark});

  final List<BackgroundAgentStatus> items;
  final bool isDark;

  String _elapsed(DateTime startedAt) {
    final seconds = DateTime.now().toUtc().difference(startedAt).inSeconds;
    if (seconds < 5) return 'yeni başladı';
    return '$seconds sn';
  }

  String _progressLabel(BackgroundAgentStatus item) {
    final progress = item.progress;
    if (progress != null && progress.trim().isNotEmpty) return progress.trim();
    final preview = item.preview.trim();
    return preview.isEmpty ? 'analiz ediliyor…' : preview;
  }

  @override
  Widget build(BuildContext context) {
    final muted = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.onSurfaceVariantLight;
    return Container(
      margin: const EdgeInsets.fromLTRB(24, 4, 24, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.aiAccent.withValues(alpha: 0.08)
            : AppColors.aiAccent.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.aiAccent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.aiAccent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${items.length} alt ajan çalışıyor',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? AppColors.onSurfaceDark
                        : AppColors.onSurfaceLight,
                  ),
                ),
              ),
              const Icon(Icons.av_timer, size: 14, color: AppColors.aiAccent),
            ],
          ),
          const SizedBox(height: 8),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• ', style: TextStyle(fontSize: 12, color: muted)),
                  Expanded(
                    child: Text(
                      _progressLabel(item),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _elapsed(item.startedAt),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.aiAccent,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _QuestionCardState extends State<_QuestionCard> {
  final Set<String> _selected = {};

  @override
  Widget build(BuildContext context) {
    final foreground = widget.isDark
        ? AppColors.onSurfaceDark
        : AppColors.onSurfaceLight;
    final muted = widget.isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.onSurfaceVariantLight;
    return Container(
      margin: const EdgeInsets.fromLTRB(24, 4, 24, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: widget.isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.aiAccent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.quiz_outlined,
                color: AppColors.aiAccent,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                widget.question.header,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: foreground,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            widget.question.question,
            style: TextStyle(fontSize: 13, color: muted),
          ),
          const SizedBox(height: 8),
          for (final option in widget.question.options)
            InkWell(
              onTap: () => setState(() {
                if (widget.question.multiSelect) {
                  _selected.contains(option.label)
                      ? _selected.remove(option.label)
                      : _selected.add(option.label);
                } else {
                  _selected
                    ..clear()
                    ..add(option.label);
                }
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      widget.question.multiSelect
                          ? (_selected.contains(option.label)
                                ? Icons.check_box
                                : Icons.check_box_outline_blank)
                          : (_selected.contains(option.label)
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off),
                      size: 18,
                      color: _selected.contains(option.label)
                          ? AppColors.aiAccent
                          : muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            option.label,
                            style: TextStyle(fontSize: 13, color: foreground),
                          ),
                          if (option.description != null)
                            Text(
                              option.description!,
                              style: TextStyle(fontSize: 11, color: muted),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: widget.onCancel,
                child: const Text('İptal'),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _selected.isEmpty
                    ? null
                    : () => widget.onAnswer(_selected.toList(growable: false)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryContainerLight,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Yanıtla'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Fallback offer shown when a subagent failed, prompting the user to try
  /// direct analysis without subagents.
  class _FailedSubagentFallBack extends StatelessWidget {
    const _FailedSubagentFallBack({
      required this.onTryDirect,
      required this.isDark,
    });

    final VoidCallback onTryDirect;
    final bool isDark;

  @override
  Widget build(BuildContext context) {
    final foreground = isDark
        ? AppColors.onSurfaceDark
        : AppColors.onSurfaceLight;
    return Container(
      margin: const EdgeInsets.fromLTRB(24, 4, 24, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.surfaceDark.withValues(alpha: 0.3)
            : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark
              ? AppColors.aiAccent.withValues(alpha: 0.2)
              : AppColors.aiAccent.withValues(alpha: 0.15),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outlined,
            size: 20,
            color: AppColors.errorDark,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Alt ajan başarısız oldu. Finansal verileri doğrudan analiz edelim mi?',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A restrained header action button: fixed tap target, subtle surface
/// background + border, and Material hover/focus/pressed feedback tuned for
/// the dark theme. The [tooltip] doubles as the semantic label.
class _ToolbarActionButton extends StatelessWidget {
  const _ToolbarActionButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.isDark,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final muted = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.onSurfaceVariantLight;
    final interaction = isDark ? Colors.white : Colors.black;

    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      style: IconButton.styleFrom(
        minimumSize: const Size(40, 40),
        padding: const EdgeInsets.all(8),
        backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
        foregroundColor: muted,
        disabledForegroundColor: muted.withValues(alpha: 0.4),
        hoverColor: interaction.withValues(alpha: 0.06),
        focusColor: interaction.withValues(alpha: 0.10),
        highlightColor: interaction.withValues(alpha: 0.14),
        side: BorderSide(
          color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}

enum _ApprovalDecision { approve, reject }

/// In-conversation confirmation for a pending consequential tool call.
///
/// Shows the exact action category via [PendingToolApproval.label] without
/// dumping the raw arguments, and exposes 'Evet, başlat' / 'Hayır'. While a
/// decision is in flight both controls are disabled so a double decision can
/// never resolve the gate twice.
class _ApprovalPanel extends StatefulWidget {
  const _ApprovalPanel({
    required this.pending,
    required this.onApprove,
    required this.onReject,
  });

  final PendingToolApproval pending;
  final Future<void> Function() onApprove;
  final Future<void> Function() onReject;

  @override
  State<_ApprovalPanel> createState() => _ApprovalPanelState();
}

class _ApprovalPanelState extends State<_ApprovalPanel> {
  _ApprovalDecision? _inFlight;

  bool get _resolving => _inFlight != null;

  Future<void> _decide(_ApprovalDecision decision) async {
    if (_resolving) return;
    setState(() => _inFlight = decision);
    try {
      await (decision == _ApprovalDecision.approve
          ? widget.onApprove()
          : widget.onReject());
    } finally {
      if (mounted) setState(() => _inFlight = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = isDark
        ? AppColors.onSurfaceDark
        : AppColors.onSurfaceLight;
    final muted = isDark
        ? AppColors.onSurfaceVariantDark
        : AppColors.onSurfaceVariantLight;
    final (icon, description) = _approvalMeta(widget.pending);

    return Semantics(
      container: true,
      label: 'Onay gerekiyor',
      child: Container(
        margin: const EdgeInsets.fromLTRB(24, 4, 24, 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.billAmber.withValues(alpha: isDark ? 0.08 : 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.billAmber.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: AppColors.billAmber),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.pending.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: foreground,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              description,
              style: TextStyle(fontSize: 13, height: 1.45, color: muted),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _resolving
                      ? null
                      : () => _decide(_ApprovalDecision.reject),
                  child: _inFlight == _ApprovalDecision.reject
                      ? _ApprovalSpinner(color: muted)
                      : const Text('Hayır'),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _resolving
                      ? null
                      : () => _decide(_ApprovalDecision.approve),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryContainerLight,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: AppColors.primaryContainerLight
                        .withValues(alpha: 0.5),
                    disabledForegroundColor: Colors.white70,
                  ),
                  child: _inFlight == _ApprovalDecision.approve
                      ? const _ApprovalSpinner(color: Colors.white)
                      : const Text('Evet, başlat'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ApprovalSpinner extends StatelessWidget {
  const _ApprovalSpinner({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 16,
      height: 16,
      child: CircularProgressIndicator(strokeWidth: 2, color: color),
    );
  }
}

/// Calm, category-level copy for a pending consequential tool call. Deliberately
/// avoids rendering [PendingToolApproval.arguments] so sensitive/raw payloads
/// (prompts, identifiers, amounts) are never dumped into the conversation.
(IconData, String) _approvalMeta(PendingToolApproval pending) {
  return switch (pending.toolName) {
    'spawn_agent' => (
      Icons.account_tree_outlined,
      'Asistan, bu görevi arka planda çalışacak bağımsız bir alt ajana '
          'devretmek istiyor. Alt ajan yalnızca sizin onayınızdan sonra '
          'başlatılır.',
    ),
    'spawn_workflow' => (
      Icons.workspaces_outlined,
      'Asistan, bu görevi adımlara bölerek bir workflow olarak çalıştırmak '
          'istiyor. Workflow; faturalarınızı, aboneliklerinizi ve bütçenizi '
          'analiz edebilir ve yalnızca onayınızdan sonra başlar.',
    ),
    'permission_mode' => (
      Icons.admin_panel_settings_outlined,
      'Asistan, bu konuşmanın izin modunu değiştirmek istiyor. Bu ayar, '
          'sonraki işlemlerin onay gerektirip gerektirmemesini etkiler.',
    ),
    _ => (
      Icons.open_in_new_rounded,
      'Asistan, hesabınızı veya verilerinizi etkileyen bir işlem başlatmak '
          'istiyor. Bu işlem yalnızca onayınızdan sonra çalıştırılır.',
    ),
  };
}
