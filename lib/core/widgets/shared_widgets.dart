import 'package:flutter/material.dart';
import '../theme/app_icons.dart';
import '../../core/theme/app_colors.dart';

class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final bool isFilled;

  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.isFilled = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: isFilled
            ? color.withValues(alpha: 0.12)
            : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  static StatusBadge paid({String label = 'Ödendi'}) =>
      StatusBadge(label: label, color: AppColors.success);

  static StatusBadge dueSoon({String label = 'Vadesi Yakın'}) =>
      StatusBadge(label: label, color: AppColors.billAmber);

  static StatusBadge overdue({String label = 'Gecikmiş'}) =>
      StatusBadge(label: label, color: AppColors.danger);

  static StatusBadge aiTag({String label = 'AI'}) =>
      StatusBadge(label: label, color: AppColors.aiAccent);
}

class MetricCard extends StatefulWidget {
  final String title;
  final String value;
  final String? subtitle;
  final Widget? trailing;
  final Widget? child;
  final VoidCallback? onTap;
  final bool isLoading;
  final bool isError;

  const MetricCard({
    super.key,
    required this.title,
    required this.value,
    this.subtitle,
    this.trailing,
    this.child,
    this.onTap,
    this.isLoading = false,
    this.isError = false,
  });

  /// Loading state MetricCard with spinner
  static MetricCard loadingIndicator() => MetricCard(
        title: 'Yükleniyor...',
        value: '--',
        subtitle: '',
        trailing: const CircularProgressIndicator(),
        onTap: null,
        isLoading: true,
      );

  /// Error state MetricCard with error icon
  static MetricCard errorIndicator() => MetricCard(
        title: 'Hata',
        value: '--',
        subtitle: 'Veri yüklenemedi',
        trailing: const Icon(Icons.error, color: AppColors.errorLight),
        onTap: null,
        isError: true,
      );

  @override
  State<MetricCard> createState() => _MetricCardState();
}

class _MetricCardState extends State<MetricCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Loading or error state
    if (widget.isLoading) {
      return _buildLoadingState(isDark);
    }
    if (widget.isError) {
      return _buildErrorState(isDark);
    }

    return _buildNormalState(isDark);
  }

  Widget _buildNormalState(bool isDark) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDark : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _isHovered
                  ? (isDark
                      ? AppColors.primaryDark.withValues(alpha: 0.4)
                      : AppColors.primaryContainerLight.withValues(
                          alpha: 0.4,
                        ))
                  : (isDark
                      ? AppColors.cardBorderDark
                      : AppColors.cardBorderLight),
            ),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: AppColors.primaryContainerLight.withValues(
                        alpha: 0.08,
                      ),
                      blurRadius: 20,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    widget.title.toUpperCase(),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.05,
                      color: isDark
                          ? AppColors.onSurfaceVariantDark
                          : AppColors.onSurfaceVariantLight,
                    ),
                  ),
                  widget.trailing ?? const SizedBox.shrink(),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                widget.value,
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.02,
                  color: isDark
                      ? AppColors.onSurfaceDark
                      : AppColors.onSurfaceLight,
                ),
              ),
              if (widget.subtitle != null) ...[
                const SizedBox(height: 8),
                Text(
                  widget.subtitle!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.success,
                  ),
                ),
              ],
              if (widget.child != null) ...[
                const SizedBox(height: 16),
                widget.child!,
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingState(bool isDark) {
    return Container(
      color: isDark ? AppColors.surfaceDark : Colors.white,
      padding: const EdgeInsets.all(24),
      child: const Center(child: CircularProgressIndicator()),
    );
  }

  Widget _buildErrorState(bool isDark) {
    return Container(
      color: isDark ? AppColors.surfaceDark : Colors.white,
      padding: const EdgeInsets.all(24),
      child: const Center(
        child: Text(
          'Veri yüklenemedi',
          style: TextStyle(
            color: AppColors.errorDark,
            fontSize: 14,
          ),
        ),
      ),
    );
  }
}

class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isPrimary;
  final IconData? icon;
  final bool isExpanded;

  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.isPrimary = true,
    this.icon,
    this.isExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final child = isPrimary
        ? ElevatedButton.icon(
            onPressed: onPressed,
            icon: icon != null ? Icon(icon, size: 18) : const SizedBox.shrink(),
            label: Text(label),
          )
        : OutlinedButton.icon(
            onPressed: onPressed,
            icon: icon != null ? Icon(icon, size: 18) : const SizedBox.shrink(),
            label: Text(label),
          );

    return isExpanded ? SizedBox(width: double.infinity, child: child) : child;
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final String? badge;

  const SectionHeader({
    super.key,
    required this.title,
    this.trailing,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Row(
      children: [
        Icon(
          AppIcons.sparkles,
          size: 28,
          color: isDark
              ? AppColors.primaryDark
              : AppColors.primaryContainerLight,
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: isDark ? AppColors.onSurfaceDark : AppColors.onSurfaceLight,
          ),
        ),
        if (badge != null) ...[
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color:
                  (isDark
                          ? AppColors.primaryDark
                          : AppColors.primaryContainerLight)
                      .withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              badge!,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: isDark
                    ? AppColors.primaryDark
                    : AppColors.primaryContainerLight,
                letterSpacing: 0.05,
              ),
            ),
          ),
        ],
        const Spacer(),
        trailing ?? const SizedBox.shrink(),
      ],
    );
  }
}