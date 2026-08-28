import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/models/subscription_model.dart';
import '../subscription_actions.dart';
import '../widgets/add_subscription_form.dart';
import '../widgets/subscription_detail_panel.dart';

/// A structured savings suggestion that is always tied to a concrete action:
/// either a target subscription to review or the "start adding" empty state.
class _Suggestion {
  final String text;
  final String action;
  final Color color;
  final IconData icon;
  final SubscriptionModel? target;

  const _Suggestion({
    required this.text,
    required this.action,
    required this.color,
    required this.icon,
    this.target,
  });
}

class SubscriptionsScreen extends ConsumerStatefulWidget {
  const SubscriptionsScreen({super.key});

  @override
  ConsumerState<SubscriptionsScreen> createState() =>
      _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends ConsumerState<SubscriptionsScreen> {
  bool showAddForm = false;
  bool showDetailPanel = false;
  SubscriptionModel? selectedSub;

  static const _categoryColors = {
    'Eğlence': Color(0xFF4FA9A9),
    'Yazılım': AppColors.primaryContainerLight,
    'Fitness': Color(0xFF87CACA),
    'Diğer': Color(0xFFB9ECEE),
  };

  Color _getCategoryColor(String category) {
    return _categoryColors[category] ?? _categoryColors['Diğer']!;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subsAsync = ref.watch(subscriptionsProvider);
    final userId = ref.watch(currentUserProvider).valueOrNull?.uid ?? '';

    return Stack(
      children: [
        Row(
          children: [
            Expanded(
              child: subsAsync.when(
                data: (subs) =>
                    _buildContent(context, ref, subs, userId, isDark),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Hata: $e')),
              ),
            ),
            if (showDetailPanel)
              subsAsync.when(
                data: (subs) {
                  // Keep the panel in sync with the live stream so a
                  // cancelled subscription immediately reflects its new state.
                  final displaySub = subs.firstWhere(
                    (s) => s.id == selectedSub?.id,
                    orElse: () => selectedSub!,
                  );
                  return SubscriptionDetailPanel(
                    sub: displaySub,
                    userId: userId,
                    onClose: () => setState(() {
                      showDetailPanel = false;
                      selectedSub = null;
                    }),
                  );
                },
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
              ),
          ],
        ),
        if (showAddForm)
          Positioned.fill(
            child: Container(
              color: Colors.black54,
              child: Center(
                child: AddSubscriptionForm(
                  userId: userId,
                  onClose: () => setState(() => showAddForm = false),
                ),
              ),
            ),
          ),
      ],
    );
  }

  void _openDetail(SubscriptionModel sub) {
    setState(() {
      selectedSub = sub;
      showDetailPanel = true;
    });
  }

  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    List<SubscriptionModel> subs,
    String userId,
    bool isDark,
  ) {
    final activeSubs = subs.where((s) => s.isActive).toList();
    final monthlyTotal =
        activeSubs
            .where((s) => s.billingCycle == 'monthly')
            .fold<double>(0, (sum, s) => sum + s.amount) +
        activeSubs
            .where((s) => s.billingCycle == 'yearly')
            .fold<double>(0, (sum, s) => sum + s.amount / 12);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Abonelikler',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.onSurfaceDark
                          : AppColors.onSurfaceLight,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${activeSubs.length} aktif abonelik · Aylık toplam ${NumberFormat.currency(locale: 'tr', symbol: '₺').format(monthlyTotal)}',
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark
                          ? AppColors.onSurfaceVariantDark
                          : AppColors.onSurfaceVariantLight,
                    ),
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: () => setState(() => showAddForm = true),
                icon: const Icon(AppIcons.plus, size: 18),
                label: const Text('Abonelik Ekle'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryContainerLight,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),
          _buildSummaryCard(activeSubs, monthlyTotal, isDark),
          const SizedBox(height: 32),
          // All subscriptions (active and cancelled/paused) are shown so a
          // cancelled subscription can still be found and re-activated.
          _buildSubscriptionGrid(ref, subs, userId, isDark),
          const SizedBox(height: 32),
          _buildSavingsSuggestions(activeSubs, isDark),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(
    List<SubscriptionModel> subs,
    double monthlyTotal,
    bool isDark,
  ) {
    final categoryTotals = <String, double>{};
    for (final sub in subs) {
      final amount = sub.billingCycle == 'yearly'
          ? sub.amount / 12
          : sub.amount;
      categoryTotals[sub.category] =
          (categoryTotals[sub.category] ?? 0) + amount;
    }

    final sections = categoryTotals.entries.map((e) {
      return PieChartSectionData(
        value: e.value,
        color: _getCategoryColor(e.key),
        radius: 30,
        showTitle: false,
      );
    }).toList();

    if (sections.isEmpty) {
      sections.add(
        PieChartSectionData(
          value: 1,
          color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
          radius: 30,
          showTitle: false,
        ),
      );
    }

    final legendItems = categoryTotals.entries.map((e) {
      final percent = monthlyTotal > 0
          ? (e.value / monthlyTotal * 100).toStringAsFixed(0)
          : '0';
      return _legendItem(
        e.key,
        NumberFormat.currency(locale: 'tr', symbol: '₺').format(e.value),
        '%$percent pay',
        _getCategoryColor(e.key),
        isDark,
      );
    }).toList();

    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 192,
            height: 192,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    sectionsSpace: 0,
                    centerSpaceRadius: 50,
                    sections: sections,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Toplam',
                      style: TextStyle(
                        fontSize: 14,
                        color: isDark
                            ? AppColors.onSurfaceVariantDark
                            : AppColors.onSurfaceVariantLight,
                      ),
                    ),
                    Text(
                      NumberFormat.currency(
                        locale: 'tr',
                        symbol: '₺',
                      ).format(monthlyTotal),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 48),
          Expanded(
            child: Row(
              children: [
                for (int i = 0; i < legendItems.length && i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 32),
                  legendItems[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendItem(
    String label,
    String amount,
    String share,
    Color color,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          amount,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
        ),
        Text(
          share,
          style: TextStyle(
            fontSize: 14,
            color: isDark
                ? AppColors.onSurfaceVariantDark
                : AppColors.onSurfaceVariantLight,
          ),
        ),
      ],
    );
  }

  Widget _buildSubscriptionGrid(
    WidgetRef ref,
    List<SubscriptionModel> subs,
    String userId,
    bool isDark,
  ) {
    // Fewer, wider columns on narrow surfaces: the card content (icon row,
    // name, cycle chip, amount, next-billing date, status footer) needs more
    // height than a fixed 4-column cell provides at smaller widths, which
    // otherwise overflows the cell once the grid reflows to extra rows.
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = switch (constraints.maxWidth) {
          >= 1200 => 4,
          >= 900 => 3,
          >= 600 => 2,
          _ => 1,
        };
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 20,
            mainAxisSpacing: 20,
            childAspectRatio: 1.0,
          ),
          itemCount: subs.length,
          itemBuilder: (context, index) {
            final sub = subs[index];
            return _subscriptionCard(ref, sub, userId, isDark);
          },
        );
      },
    );
  }

  Widget _subscriptionCard(
    WidgetRef ref,
    SubscriptionModel sub,
    String userId,
    bool isDark,
  ) {
    return _SubscriptionCardWidget(
      ref: ref,
      sub: sub,
      userId: userId,
      isDark: isDark,
      onTap: () => _openDetail(sub),
      getCategoryColor: _getCategoryColor,
    );
  }

  Widget _buildSavingsSuggestions(List<SubscriptionModel> subs, bool isDark) {
    final suggestions = _buildSuggestions(subs);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              AppIcons.sparkles,
              color: AppColors.primaryContainerLight,
            ),
            const SizedBox(width: 12),
            Text(
              'Tasarruf Önerileri',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: isDark
                    ? AppColors.onSurfaceDark
                    : AppColors.onSurfaceLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            for (int i = 0; i < suggestions.length && i < 2; i++) ...[
              if (i > 0) const SizedBox(width: 20),
              Expanded(child: _suggestionCard(context, suggestions[i], isDark)),
            ],
          ],
        ),
      ],
    );
  }

  List<_Suggestion> _buildSuggestions(List<SubscriptionModel> subs) {
    final suggestions = <_Suggestion>[];

    final monthlySubs = subs.where((s) => s.billingCycle == 'monthly').toList();
    if (monthlySubs.isNotEmpty) {
      final totalMonthly = monthlySubs.fold<double>(
        0,
        (sum, s) => sum + s.amount,
      );
      // Most impactful monthly subscription to review for a yearly switch.
      final target = monthlySubs.reduce((a, b) => a.amount >= b.amount ? a : b);
      suggestions.add(
        _Suggestion(
          text:
              'Tüm aylık aboneliklerinizi toplam ${NumberFormat.currency(locale: 'tr', symbol: '₺').format(totalMonthly)}. Yıllık plana geçerseniz genellikle %20 tasarruf edebilirsiniz.',
          action: 'İncele',
          color: AppColors.primaryContainerLight,
          icon: AppIcons.trendingDown,
          target: target,
        ),
      );
    }
    if (subs.length > 3) {
      // Largest active subscription: the most obvious candidate to cancel.
      final target = subs.reduce((a, b) => a.amount >= b.amount ? a : b);
      suggestions.add(
        _Suggestion(
          text:
              '${subs.length} aktif aboneliğiniz var. Kullanmadığınız abonelikleri iptal ederek tasarruf edebilirsiniz.',
          action: 'Harekete Geç',
          color: AppColors.danger,
          icon: AppIcons.eyeOff,
          target: target,
        ),
      );
    }

    if (suggestions.isEmpty) {
      suggestions.add(
        _Suggestion(
          text:
              'Henüz aboneliğiniz bulunmuyor. Aboneliklerinizi ekleyerek takip etmeye başlayın.',
          action: 'Başla',
          color: AppColors.primaryContainerLight,
          icon: AppIcons.plus,
        ),
      );
    }

    return suggestions;
  }

  Widget _suggestionCard(
    BuildContext context,
    _Suggestion suggestion,
    bool isDark,
  ) {
    final target = suggestion.target;
    final enabled = target != null || suggestion.action == 'Başla';
    return _SuggestionCardWidget(
      text: suggestion.text,
      action: suggestion.action,
      color: suggestion.color,
      icon: suggestion.icon,
      isDark: isDark,
      enabled: enabled,
      onTap: () {
        if (suggestion.action == 'Başla') {
          setState(() => showAddForm = true);
        } else if (target != null) {
          _openDetail(target);
        }
      },
    );
  }
}

class _SubscriptionCardWidget extends StatefulWidget {
  final WidgetRef ref;
  final SubscriptionModel sub;
  final String userId;
  final bool isDark;
  final VoidCallback onTap;
  final Color Function(String) getCategoryColor;

  const _SubscriptionCardWidget({
    required this.ref,
    required this.sub,
    required this.userId,
    required this.isDark,
    required this.onTap,
    required this.getCategoryColor,
  });

  @override
  State<_SubscriptionCardWidget> createState() =>
      _SubscriptionCardWidgetState();
}

class _SubscriptionCardWidgetState extends State<_SubscriptionCardWidget> {
  bool _isHovered = false;

  Future<void> _handleToggle(bool value) async {
    final sub = widget.sub;
    if (sub.isActive && !value) {
      // Turning a running subscription off always asks for confirmation;
      // nothing is persisted unless the user confirms.
      await cancelSubscriptionWithConfirmation(
        context: context,
        ref: widget.ref,
        userId: widget.userId,
        sub: sub,
      );
      return;
    }
    if (!sub.isActive && value) {
      // Re-activation is direct, no confirmation required.
      final ok = await reactivateSubscription(
        ref: widget.ref,
        userId: widget.userId,
        sub: sub,
      );
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Abonelik güncellenemedi')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final sub = widget.sub;
    final color = widget.getCategoryColor(sub.category);
    final hasPriceIncrease =
        sub.priceHistory.length >= 2 &&
        sub.priceHistory.last > sub.priceHistory[sub.priceHistory.length - 2];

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
                  ? color.withValues(alpha: 0.4)
                  : (isDark
                        ? AppColors.cardBorderDark
                        : AppColors.cardBorderLight),
            ),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.08),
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
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: _isHovered
                          ? color.withValues(alpha: 0.2)
                          : color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(AppIcons.play, color: color, size: 24),
                  ),
                  Switch(
                    value: sub.isActive,
                    onChanged: _handleToggle,
                    activeThumbColor: AppColors.primaryContainerLight,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                sub.serviceName,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? AppColors.onSurfaceDark
                      : AppColors.onSurfaceLight,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _isHovered
                      ? color.withValues(alpha: 0.1)
                      : (isDark
                            ? AppColors.surfaceDark
                            : const Color(0xFFF1F3FF)),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  sub.billingCycle == 'monthly' ? 'Aylık' : 'Yıllık',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.05,
                    color: _isHovered ? color : null,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                NumberFormat.currency(
                  locale: 'tr',
                  symbol: '₺',
                ).format(sub.amount),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Sıradaki: ${DateFormat('d MMMM yyyy', 'tr').format(sub.nextBillingDate)}',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark
                      ? AppColors.onSurfaceVariantDark
                      : AppColors.onSurfaceVariantLight,
                ),
              ),
              const Spacer(),
              if (hasPriceIncrease)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.billAmberLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        AppIcons.alertTriangle,
                        size: 12,
                        color: AppColors.billAmber,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Fiyat Artışı',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.billAmber,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Text(
                  'Sabit Fiyat',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark
                        ? AppColors.onSurfaceVariantDark
                        : AppColors.onSurfaceVariantLight,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SuggestionCardWidget extends StatefulWidget {
  final String text;
  final String action;
  final Color color;
  final IconData icon;
  final bool isDark;
  final bool enabled;
  final VoidCallback? onTap;

  const _SuggestionCardWidget({
    required this.text,
    required this.action,
    required this.color,
    required this.icon,
    required this.isDark,
    required this.enabled,
    this.onTap,
  });

  @override
  State<_SuggestionCardWidget> createState() => _SuggestionCardWidgetState();
}

class _SuggestionCardWidgetState extends State<_SuggestionCardWidget> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final enabled = widget.enabled && widget.onTap != null;

    return MouseRegion(
      onEnter: enabled ? (_) => setState(() => _isHovered = true) : null,
      onExit: enabled ? (_) => setState(() => _isHovered = false) : null,
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: enabled ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDark : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _isHovered
                  ? widget.color.withValues(alpha: 0.4)
                  : (isDark
                        ? AppColors.cardBorderDark
                        : AppColors.cardBorderLight),
            ),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: widget.color.withValues(alpha: 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _isHovered
                      ? widget.color.withValues(alpha: 0.2)
                      : widget.color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(widget.icon, color: widget.color, size: 20),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.text,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: isDark
                            ? AppColors.onSurfaceDark
                            : AppColors.onSurfaceLight,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          widget.action,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: enabled
                                ? (_isHovered
                                      ? widget.color
                                      : AppColors.primaryContainerLight)
                                : (isDark
                                      ? AppColors.onSurfaceVariantDark
                                      : AppColors.onSurfaceVariantLight),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          AppIcons.arrowRight,
                          size: 16,
                          color: enabled
                              ? (_isHovered
                                    ? widget.color
                                    : AppColors.primaryContainerLight)
                              : (isDark
                                    ? AppColors.onSurfaceVariantDark
                                    : AppColors.onSurfaceVariantLight),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
