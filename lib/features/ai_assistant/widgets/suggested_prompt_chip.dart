import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

class SuggestedPromptChip extends StatefulWidget {
  final String label;
  final VoidCallback onTap;

  const SuggestedPromptChip({
    super.key,
    required this.label,
    required this.onTap,
  });

  @override
  State<SuggestedPromptChip> createState() => _SuggestedPromptChipState();
}

class _SuggestedPromptChipState extends State<SuggestedPromptChip> {
  bool _isHovered = false;
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.ease,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: _isHovered
                ? AppColors.primaryContainerLight.withValues(alpha: 0.05)
                : (isDark ? AppColors.surfaceDark : Colors.white),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _isHovered
                  ? AppColors.primaryContainerLight.withValues(alpha: 0.2)
                  : (isDark
                        ? AppColors.cardBorderDark
                        : AppColors.cardBorderLight),
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 14,
              color: _isHovered
                  ? AppColors.primaryContainerLight
                  : (isDark
                        ? AppColors.onSurfaceDark
                        : AppColors.onSurfaceLight),
            ),
          ),
        ),
      ),
    );
  }
}
