import 'package:agent_harness_flutter/agent_harness_flutter.dart';
import 'package:flutter/material.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';

class ChatBubble extends StatelessWidget {
  final bool isUser;
  final String text;
  final bool hasChart;
  final bool isStreaming;
  final List<UiToolCall>? toolCalls;
  final String? thinking;

  const ChatBubble({
    super.key,
    required this.isUser,
    required this.text,
    this.hasChart = false,
    this.isStreaming = false,
    this.toolCalls,
    this.thinking,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (isUser) {
      return _buildUserBubble(isDark);
    }

    return _buildAiBubble(isDark);
  }

  Widget _buildUserBubble(bool isDark) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        constraints: const BoxConstraints(maxWidth: 480),
        decoration: BoxDecoration(
          color: AppColors.primaryContainerLight,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(4),
          ),
        ),
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            height: 1.5,
          ),
        ),
      ),
    );
  }

  Widget _buildAiBubble(bool isDark) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.sidebarBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                AppIcons.sparkles,
                color: AppColors.aiAccent,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceDark : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark
                        ? AppColors.cardBorderDark
                        : AppColors.cardBorderLight,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (toolCalls != null && toolCalls!.isNotEmpty)
                      _buildToolCalls(isDark),
                    if (isStreaming && thinking != null && thinking!.isNotEmpty)
                      _ThinkingBlock(thinking: thinking!, isDark: isDark),
                    if (text.isNotEmpty)
                      GptMarkdown(
                        text,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.6,
                          color: isDark
                              ? AppColors.onSurfaceDark
                              : AppColors.onSurfaceLight,
                        ),
                      ),
                    if (isStreaming &&
                        text.isEmpty &&
                        (toolCalls == null || toolCalls!.isEmpty))
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: SizedBox(
                          width: 16,
                          height: 2,
                          child: LinearProgressIndicator(
                            backgroundColor: Colors.transparent,
                            valueColor: const AlwaysStoppedAnimation(
                              AppColors.aiAccent,
                            ),
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                      ),
                    if (hasChart) ...[
                      const SizedBox(height: 16),
                      _miniBarChart(isDark),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolCalls(bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: toolCalls!
            .map((tc) => _buildToolCallStep(tc, isDark))
            .toList(),
      ),
    );
  }

  Widget _buildToolCallStep(UiToolCall tc, bool isDark) {
    final (icon, color, label) = _getToolCallStatusInfo(tc);

    final toolDisplayName = _getToolDisplayName(tc.toolName);

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 16, height: 16, child: icon),
          const SizedBox(width: 8),
          Text(
            toolDisplayName,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: isDark
                  ? AppColors.onSurfaceVariantDark
                  : AppColors.onSurfaceVariantLight,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  (Widget, Color, String) _getToolCallStatusInfo(UiToolCall tc) {
    switch (tc.status) {
      case UiToolCallStatus.requested:
      case UiToolCallStatus.started:
      case UiToolCallStatus.progress:
        return (
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.aiAccent,
            ),
          ),
          AppColors.aiAccent,
          'çalıştırılıyor',
        );
      case UiToolCallStatus.completed:
        return (
          const Icon(
            Icons.check_circle_outline,
            size: 14,
            color: AppColors.success,
          ),
          AppColors.success,
          'tamamlandı',
        );
      case UiToolCallStatus.failed:
        return (
          const Icon(Icons.error_outline, size: 14, color: AppColors.danger),
          AppColors.danger,
          'hata',
        );
      case UiToolCallStatus.cancelled:
        return (
          const Icon(
            Icons.cancel_outlined,
            size: 14,
            color: AppColors.onSurfaceVariantDark,
          ),
          AppColors.onSurfaceVariantDark,
          'iptal',
        );
      case UiToolCallStatus.approvalRequired:
        return (
          const Icon(
            Icons.pending_outlined,
            size: 14,
            color: AppColors.billAmber,
          ),
          AppColors.billAmber,
          'onay bekliyor',
        );
    }
  }

  String _getToolDisplayName(String toolName) {
    switch (toolName) {
      case 'get_bills':
        return 'Faturalar okunuyor';
      case 'get_subscriptions':
        return 'Abonelikler okunuyor';
      case 'get_budget':
        return 'Bütçe verisi alınıyor';
      case 'analyze_spending':
        return 'Harcama analiz ediliyor';
      case 'get_bill_summary':
        return 'Finansal özet hazırlanıyor';
      case 'skill':
        return 'Finans uzmanlığı yükleniyor';
      case 'ask_user':
        return 'Bilgi isteniyor';
      case 'permission_mode':
        return 'İzin modu güncelleniyor';
      case 'spawn_agent':
        return 'Alt ajan başlatılıyor';
      case 'spawn_workflow':
        return 'Finansal workflow başlatılıyor';
      default:
        return toolName;
    }
  }

  Widget _miniBarChart(bool isDark) {
    final data = [
      _BarData('Market', 0.8, AppColors.primaryContainerLight),
      _BarData('Ulaşım', 0.6, AppColors.billAmber),
      _BarData('Faturalar', 0.4, AppColors.success),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: data.map((d) {
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              children: [
                Container(
                  height: 60,
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: double.infinity,
                    height: d.value * 60,
                    decoration: BoxDecoration(
                      color: d.color,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(4),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  d.label,
                  style: TextStyle(
                    fontSize: 10,
                    color: isDark
                        ? AppColors.onSurfaceVariantDark
                        : AppColors.onSurfaceVariantLight,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _BarData {
  final String label;
  final double value;
  final Color color;

  _BarData(this.label, this.value, this.color);
}

class _ThinkingBlock extends StatefulWidget {
  final String thinking;
  final bool isDark;

  const _ThinkingBlock({required this.thinking, required this.isDark});

  @override
  State<_ThinkingBlock> createState() => _ThinkingBlockState();
}

class _ThinkingBlockState extends State<_ThinkingBlock> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: () => setState(() => _expanded = !_expanded),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: widget.isDark
                ? AppColors.aiAccent.withValues(alpha: 0.06)
                : AppColors.aiAccent.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: AppColors.aiAccent.withValues(alpha: 0.15),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_down
                        : Icons.keyboard_arrow_right,
                    size: 14,
                    color: AppColors.aiAccent,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Düşünme süreci',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.aiAccent,
                    ),
                  ),
                ],
              ),
              if (_expanded) ...[
                const SizedBox(height: 8),
                Text(
                  widget.thinking,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: widget.isDark
                        ? AppColors.onSurfaceVariantDark
                        : AppColors.onSurfaceVariantLight,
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
