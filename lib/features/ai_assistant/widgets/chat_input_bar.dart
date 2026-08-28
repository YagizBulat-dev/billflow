import 'package:flutter/material.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';

class ChatInputBar extends StatefulWidget {
  final bool isProcessing;
  final int queuedCount;
  final TextEditingController controller;
  final VoidCallback onSend;
  final VoidCallback onCancel;

  const ChatInputBar({
    super.key,
    required this.isProcessing,
    this.queuedCount = 0,
    required this.controller,
    required this.onSend,
    required this.onCancel,
  });

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final FocusNode _focusNode = FocusNode();
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(ChatInputBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.controller.text.trim().isEmpty) return;
    widget.onSend();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  void _onTextChanged() {
    final hasText = widget.controller.text.trim().isNotEmpty;
    if (hasText != _hasText) {
      setState(() => _hasText = hasText);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark
                ? AppColors.cardBorderDark
                : AppColors.cardBorderLight,
          ),
        ),
      ),
      child: Column(
        children: [
          if (widget.isProcessing)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(
                backgroundColor: Colors.transparent,
                valueColor: AlwaysStoppedAnimation(AppColors.aiAccent),
              ),
            ),
          if (widget.queuedCount > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.schedule_send,
                    size: 14,
                    color: AppColors.aiAccent,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      widget.queuedCount == 1
                          ? '1 mesaj sırada — mevcut yanıt bitince gönderilecek'
                          : '${widget.queuedCount} mesaj sırada — mevcut yanıt bitince gönderilecek',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? AppColors.onSurfaceVariantDark
                            : AppColors.onSurfaceVariantLight,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Container(
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : const Color(0xFFF9F9FF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? AppColors.cardBorderDark
                    : AppColors.cardBorderLight,
              ),
            ),
            child: Row(
              children: [
                const SizedBox(width: 4),
                IconButton(
                  icon: const Icon(AppIcons.paperclip, size: 20),
                  onPressed: () {},
                  color: isDark
                      ? AppColors.onSurfaceVariantDark
                      : AppColors.onSurfaceVariantLight,
                ),
                Expanded(
                  child: shadcn.TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    textInputAction: TextInputAction.send,
                    style: TextStyle(
                      color: isDark
                          ? AppColors.onSurfaceDark
                          : AppColors.onSurfaceLight,
                      fontSize: 14,
                    ),
                    placeholder: Text(
                      'Finansmanınla ilgili bir şey sor...',
                      style: TextStyle(
                        color: isDark
                            ? AppColors.onSurfaceVariantDark
                            : AppColors.onSurfaceVariantLight,
                      ),
                    ),
                    onChanged: (_) {},
                    onSubmitted: (_) => _submit(),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Container(
                    decoration: BoxDecoration(
                      color: widget.isProcessing
                          ? Colors.redAccent.withValues(alpha: 0.8)
                          : (_hasText
                                ? AppColors.primaryContainerLight
                                : (isDark
                                      ? AppColors.surfaceVariantDark
                                      : AppColors.surfaceVariantLight)),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: IconButton(
                      icon: Icon(
                        widget.isProcessing
                            ? Icons.stop_rounded
                            : AppIcons.send,
                        size: 20,
                        color: Colors.white,
                      ),
                      onPressed: widget.isProcessing
                          ? widget.onCancel
                          : (_hasText ? widget.onSend : null),
                      splashRadius: 20,
                    ),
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
