import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/category_color.dart';
import '../../core/utils/category_color_options.dart';
import '../../core/utils/chart_tooltip.dart';
import '../../domain/entities/app_settings.dart';
import '../providers/app_providers.dart';
import '../widgets/category_treemap.dart';
import 'analytics_shared.dart';

class BudgetTab extends ConsumerStatefulWidget {
  final String monthLabel;
  final AppMode appMode;
  final bool isDark;
  final bool useProjectionDefault;
  final bool usePaidFill;
  final bool showCostNature;
  final String? budgetTotalBarColor;

  final String Function(double) money;
  final String Function(double) money0;

  // Budgets by category
  final List<Segment> segments;
  final double total;

  // Performance
  final List<BudgetRow> budgetRows;
  final double totalSpentFill;
  final double totalBudget;
  final List<MapEntry<String, double>> unbudgeted;

  // Fixed / variable mix
  final double mixFixed;
  final double mixVariable;
  final double mixSavings;
  final List<FvMonth> mixHistory;

  // Trends (projection mode)
  final List<String> trendMonthLabels;
  final List<CategoryTrend> topTrends;

  final List<BudgetReviewMonth> reviewMonths;

  const BudgetTab({
    super.key,
    required this.monthLabel,
    required this.appMode,
    required this.isDark,
    required this.useProjectionDefault,
    required this.usePaidFill,
    required this.money,
    required this.money0,
    required this.segments,
    required this.total,
    required this.budgetRows,
    required this.totalSpentFill,
    required this.totalBudget,
    required this.unbudgeted,
    required this.mixFixed,
    required this.mixVariable,
    this.mixSavings = 0,
    required this.mixHistory,
    required this.trendMonthLabels,
    required this.topTrends,
    required this.showCostNature,
    required this.budgetTotalBarColor,
    required this.reviewMonths,
  });

  @override
  ConsumerState<BudgetTab> createState() => _BudgetTabState();
}

class _BudgetTabState extends ConsumerState<BudgetTab> {
  CategoryView _view = CategoryView.share;
  String? _hoveredId;
  String? _selectedId;
  final Set<String> _hiddenTrendIds = {};

  BoxDecoration _totalBarDecoration({
    required AppColors colors,
    required bool over,
    required String? barColor,
  }) {
    if (over) {
      return BoxDecoration(color: colors.dangerColor);
    }

    final raw = barColor;
    if (raw == null || raw.isEmpty) {
      return BoxDecoration(
        gradient: LinearGradient(
          colors: [colors.successColor, colors.warningColor],
        ),
      );
    }
    final cc = CategoryColor.parse(raw, fallback: colors.primary);
    if (cc.isGradient) {
      return BoxDecoration(
        gradient: LinearGradient(colors: [cc.start, cc.end!]),
      );
    }
    return BoxDecoration(color: cc.start);
  }

  Future<void> _openTotalBarColorPicker() async {
    final settings =
        ref.read(settingsProvider).valueOrNull ?? const AppSettings();

    final result = await showDialog<Object?>(
      context: context,
      builder: (ctx) =>
          _TotalBarColorDialog(current: widget.budgetTotalBarColor),
    );
    if (result == null) return;

    final repo = ref.read(settingsRepositoryProvider);
    if (result == _TotalBarColorDialog.resetSentinel) {
      await repo.updateSettings(
        settings.copyWith(clearBudgetTotalBarColor: true),
      );
    } else if (result is String) {
      await repo.updateSettings(settings.copyWith(budgetTotalBarColor: result));
    }
    ref.invalidate(settingsProvider);
  }

  Future<void> _toggleIncludeSavings(AppSettings settings) async {
    final repo = ref.read(settingsRepositoryProvider);
    await repo.updateSettings(
      settings.copyWith(
        includeSavingsInBudgetReview: !settings.includeSavingsInBudgetReview,
      ),
    );
    ref.invalidate(settingsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final barColor = settings.budgetTotalBarColor;
    final showReview = widget.appMode != AppMode.projection;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Budgets by Category ──────────────────────────────────────
        AnalyticsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    'Budgets by Category',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 16),
                  ViewToggle(
                    view: _view,
                    showRanked: false,
                    onChanged: (v) => setState(() => _view = v),
                  ),
                  const Spacer(),
                  Text(
                    widget.monthLabel,
                    style: TextStyle(fontSize: 14, color: colors.textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                widget.total > 0
                    ? (widget.useProjectionDefault
                          ? 'Manually set limit, otherwise projection amount · ${widget.money(widget.total)}'
                          : 'Manually set amounts only · ${widget.money(widget.total)}')
                    : (widget.useProjectionDefault
                          ? 'No budgets yet — add projections or Set budgets'
                          : 'Set monthly budgets on categories to see targets'),
                style: TextStyle(fontSize: 14, color: colors.textSecondary),
              ),
              const SizedBox(height: 20),
              if (widget.segments.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    widget.useProjectionDefault
                        ? 'No budgets yet — add projections or Set amounts on Categories'
                        : 'Set monthly amounts on Categories to see budgets',
                    style: TextStyle(fontSize: 14, color: colors.textSecondary),
                  ),
                )
              else ...[
                if (_view == CategoryView.share)
                  ProportionalBar(
                    segments: widget.segments,
                    total: widget.total,
                    selectedId: _selectedId,
                    hoveredId: _hoveredId,
                    money0: widget.money0,
                    onHover: (id) => setState(() => _hoveredId = id),
                    onTap: (id) {
                      setState(() {
                        _selectedId = _selectedId == id ? null : id;
                      });
                    },
                  )
                else
                  SizedBox(
                    height: 220,
                    width: double.infinity,
                    child: CategoryTreemap(
                      items: [
                        for (final s in widget.segments)
                          TreemapItem(
                            id: s.id,
                            label: s.name,
                            value: s.amount,
                            valueLabel: widget.total > 0
                                ? '${widget.money0(s.amount)}  (${(s.amount / widget.total * 100).round()}%)'
                                : widget.money0(s.amount),
                            color: s.color,
                          ),
                      ],
                      selectedId: _selectedId,
                      hoveredId: _hoveredId,
                      onHover: (id) => setState(() => _hoveredId = id),
                      onTap: (id) {
                        setState(() {
                          _selectedId = _selectedId == id ? null : id;
                        });
                      },
                    ),
                  ),
                const SizedBox(height: 12),
                SegmentLegend(
                  segments: widget.segments,
                  total: widget.total,
                  selectedId: _selectedId,
                  money0: widget.money0,
                  onTap: (id) {
                    setState(() {
                      _selectedId = _selectedId == id ? null : id;
                    });
                  },
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 20),

        // ── Budget Performance ───────────────────────────────────────
        AnalyticsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Budget Performance',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                widget.usePaidFill ? 'Paid vs Budget' : 'Spent vs Budget',
                style: TextStyle(fontSize: 14, color: colors.textSecondary),
              ),
              const SizedBox(height: 20),
              if (widget.budgetRows.isEmpty && widget.totalSpentFill == 0)
                Text(
                  widget.useProjectionDefault
                      ? 'No budgets for this month. Add projections or Set budgets on Categories.'
                      : 'Set monthly budgets on Categories to see performance.',
                  style: TextStyle(color: colors.textSecondary),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Total',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            '${widget.money0(widget.totalSpentFill)} / ${widget.money0(widget.totalBudget)}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color:
                                  widget.totalBudget > 0 &&
                                      widget.totalSpentFill > widget.totalBudget
                                  ? colors.dangerColor
                                  : null,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Bar color',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            icon: Icon(
                              Icons.more_horiz,
                              size: 20,
                              color: colors.textSecondary,
                            ),
                            onPressed: _openTotalBarColorPicker,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.maxWidth;
                          final over =
                              widget.totalBudget > 0 &&
                              widget.totalSpentFill > widget.totalBudget;
                          final factor = widget.totalBudget > 0
                              ? (widget.totalSpentFill / widget.totalBudget)
                                    .clamp(0.0, 1.0)
                              : 0.0;
                          return SizedBox(
                            height: 10,
                            width: width,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: Stack(
                                children: [
                                  Container(
                                    color: widget.isDark
                                        ? Colors.white.withValues(alpha: 0.08)
                                        : Colors.black.withValues(alpha: 0.08),
                                  ),
                                  ClipRect(
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      widthFactor: factor,
                                      child: Container(
                                        width: width,
                                        decoration: _totalBarDecoration(
                                          colors: colors,
                                          over: over,
                                          barColor: barColor,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                ...widget.budgetRows.map((r) {
                  final progress = (r.spent / r.budget).clamp(0.0, 1.5);
                  final over = r.spent > r.budget;
                  final cc = r.catColor;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                r.name,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              '${widget.money0(r.spent)} / ${widget.money0(r.budget)}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: over ? colors.dangerColor : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: SizedBox(
                            height: 8,
                            width: double.infinity,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ColoredBox(
                                  color: widget.isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : Colors.black.withValues(alpha: 0.08),
                                ),
                                FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: progress > 1 ? 1.0 : progress,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: over
                                          ? null
                                          : (cc.isGradient ? null : cc.start),
                                      gradient: over
                                          ? LinearGradient(
                                              colors: [
                                                colors.dangerColor,
                                                colors.dangerColor.withValues(
                                                  alpha: 0.75,
                                                ),
                                              ],
                                            )
                                          : (cc.isGradient
                                                ? LinearGradient(
                                                    colors: [cc.start, cc.end!],
                                                  )
                                                : null),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                if (widget.unbudgeted.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Builder(
                      builder: (context) {
                        final unbudgetedSum = widget.unbudgeted.fold<double>(
                          0,
                          (s, e) => s + e.value,
                        );
                        final allSpend = widget.totalSpentFill + unbudgetedSum;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Unbudgeted ${widget.money0(unbudgetedSum)}',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              children: [
                                for (final e in widget.unbudgeted)
                                  Text(
                                    '${e.key} ${widget.money0(e.value)}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${widget.money0(allSpend)} all spend',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: colors.siderail,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ],
          ),
        ),

        if (showReview) ...[
          const SizedBox(height: 20),
          _SpentVsBudgetReviewCard(
            months: widget.reviewMonths,
            includeSavings: settings.includeSavingsInBudgetReview,
            money: widget.money,
            money0: widget.money0,
            onToggleSavings: () => _toggleIncludeSavings(settings),
          ),
        ],

        if (widget.showCostNature) ...[
          const SizedBox(height: 20),
          _ProjectedExpenseMixCard(
            monthLabel: widget.monthLabel,
            mixFixed: widget.mixFixed,
            mixVariable: widget.mixVariable,
            mixSavings: widget.mixSavings,
            mixHistory: widget.mixHistory,
            money: widget.money,
            money0: widget.money0,
            isDark: widget.isDark,
          ),
        ],

        if (widget.appMode == AppMode.projection) ...[
          const SizedBox(height: 20),
          _CategoryTrendsCard(
            appMode: widget.appMode,
            trendMonthLabels: widget.trendMonthLabels,
            topTrends: widget.topTrends,
            hiddenTrendIds: _hiddenTrendIds,
            isDark: widget.isDark,
            onToggle: (id) {
              setState(() {
                if (_hiddenTrendIds.contains(id)) {
                  _hiddenTrendIds.remove(id);
                } else {
                  final visible =
                      widget.topTrends.length - _hiddenTrendIds.length;
                  if (visible <= 1) return;
                  _hiddenTrendIds.add(id);
                }
              });
            },
          ),
        ],
      ],
    );
  }
}

// ── Total bar color dialog ───────────────────────────────────────────

class _TotalBarColorDialog extends StatefulWidget {
  static const resetSentinel = Object();

  final String? current;
  const _TotalBarColorDialog({this.current});

  @override
  State<_TotalBarColorDialog> createState() => _TotalBarColorDialogState();
}

class _TotalBarColorDialogState extends State<_TotalBarColorDialog> {
  late String? _selected = widget.current;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    Widget dot(String value) {
      final selected = _selected == value;
      final parsed = CategoryColor.parse(value, fallback: colors.primary);
      return GestureDetector(
        onTap: () => setState(() => _selected = value),
        child: Container(
          width: 32,
          height: 32,
          decoration: parsed.decoration().copyWith(
            border: selected ? Border.all(color: Colors.white, width: 3) : null,
          ),
        ),
      );
    }

    return AlertDialog(
      backgroundColor: colors.surface,
      title: const Text('Total bar color'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Color', style: TextStyle(color: colors.textSecondary)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [for (final c in CategoryColorOptions.solids) dot(c)],
              ),
              const SizedBox(height: 16),
              Text('Gradients', style: TextStyle(color: colors.textSecondary)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final c in CategoryColorOptions.gradients) dot(c),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () =>
              Navigator.pop(context, _TotalBarColorDialog.resetSentinel),
          child: const Text('Theme default'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _selected == null || _selected!.isEmpty
              ? null
              : () => Navigator.pop(context, _selected),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

// ── Private cards ────────────────────────────────────────────────────

class _SpentVsBudgetReviewCard extends StatelessWidget {
  final List<BudgetReviewMonth> months;
  final bool includeSavings;
  final String Function(double) money;
  final String Function(double) money0;
  final VoidCallback onToggleSavings;

  const _SpentVsBudgetReviewCard({
    required this.months,
    required this.includeSavings,
    required this.money,
    required this.money0,
    required this.onToggleSavings,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    var under = 0, over = 0, even = 0;
    var net = 0.0;
    var peak = 0.0;
    for (final m in months) {
      net += m.delta;
      if (m.delta.abs() < 0.005) {
        even++;
      } else if (m.delta > 0) {
        under++;
      } else {
        over++;
      }
      if (m.spent > peak) peak = m.spent;
      if (m.budget > peak) peak = m.budget;
    }
    final netZ = net.abs() < 0.005 ? 0.0 : net;
    final netColor = netZ == 0
        ? colors.textPrimary
        : (netZ > 0 ? colors.successColor : colors.dangerColor);

    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Spent vs budget',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                'Last 6 months',
                style: TextStyle(fontSize: 14, color: colors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  includeSavings
                      ? 'Total spent vs targets · includes savings'
                      : 'Total spent vs targets',
                  style: TextStyle(fontSize: 14, color: colors.textSecondary),
                ),
              ),
              FilterChip(
                label: const Text('Include savings'),
                selected: includeSavings,
                onSelected: (_) => onToggleSavings(),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (months.isEmpty)
            Text(
              'Not enough data yet',
              style: TextStyle(color: colors.textSecondary),
            )
          else
            Column(
              children: [
                for (final m in months)
                  _ReviewMonthRow(
                    month: m,
                    peak: peak < 1 ? 1 : peak,
                    money: money,
                    money0: money0,
                  ),
              ],
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                '$under under  ·  $over over  ·  $even even',
                style: TextStyle(fontSize: 13, color: colors.textSecondary),
              ),
              const Spacer(),
              Text(
                'Net  ${netZ > 0 ? '+' : ''}${money0(netZ)}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: netColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReviewMonthRow extends StatelessWidget {
  final BudgetReviewMonth month;
  final double peak;
  final String Function(double) money;
  final String Function(double) money0;

  const _ReviewMonthRow({
    required this.month,
    required this.peak,
    required this.money,
    required this.money0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final delta = month.delta.abs() < 0.005 ? 0.0 : month.delta;
    final over = delta < 0;
    final accent = delta == 0
        ? colors.textPrimary
        : (delta > 0 ? colors.successColor : colors.dangerColor);
    final word = delta == 0 ? 'even' : (delta > 0 ? 'under' : 'over');
    final wordLabel = '${word[0].toUpperCase()}${word.substring(1)}';

    return Tooltip(
      waitDuration: const Duration(milliseconds: 400),
      padding: EdgeInsets.zero,
      decoration: const BoxDecoration(color: Colors.transparent),
      richMessage: WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: ChartTooltipBody(
          title: '${month.label} ${month.year}',
          fill: colors.surfaceElevated,
          accent: accent,
          rows: [
            ('Spent', money(month.spent)),
            ('Budget', money(month.budget)),
            (wordLabel, money(delta.abs())),
            ('Unbudgeted', money(month.unbudgeted)),
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            SizedBox(
              width: 36,
              child: Text(
                month.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final trackW = (month.budget / peak) * w;
                  final fillW = (month.spent / peak) * w;
                  return SizedBox(
                    height: 16,
                    child: Stack(
                      children: [
                        Container(
                          width: trackW < 2 && month.budget < 0.005
                              ? 2
                              : trackW,
                          height: 16,
                          decoration: BoxDecoration(
                            color: colors.textSecondary.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        if (month.spent >= 0.005)
                          Container(
                            width: fillW.clamp(0.0, w),
                            height: 16,
                            decoration: BoxDecoration(
                              color: over ? colors.dangerColor : colors.primary,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        if (over && month.budget >= 0.005)
                          Positioned(
                            left: (trackW - 1).clamp(0.0, w),
                            top: 0,
                            bottom: 0,
                            child: Container(
                              width: 2,
                              decoration: BoxDecoration(
                                color: colors.textPrimary,
                                borderRadius: BorderRadius.circular(1),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 118,
              child: Text(
                '${money0(month.spent)} / ${money0(month.budget)}',
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 72,
              child: Text(
                delta == 0
                    ? money0(0)
                    : '${delta > 0 ? '+' : '−'}${money0(delta.abs())}',
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProjectedExpenseMixCard extends StatelessWidget {
  final String monthLabel;
  final double mixFixed;
  final double mixVariable;
  final double mixSavings;
  final List<FvMonth> mixHistory;
  final String Function(double) money;
  final String Function(double) money0;
  final bool isDark;

  const _ProjectedExpenseMixCard({
    required this.monthLabel,
    required this.mixFixed,
    required this.mixVariable,
    required this.mixSavings,
    required this.mixHistory,
    required this.money,
    required this.money0,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Projected expense mix',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                monthLabel,
                style: TextStyle(fontSize: 14, color: colors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Fixed vs variable vs savings · plan only (skipped excluded)',
            style: TextStyle(fontSize: 14, color: colors.textSecondary),
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 640;
              final left = FvThisMonthPanel(
                fixed: mixFixed,
                variable: mixVariable,
                savings: mixSavings,
                money: money,
                money0: money0,
              );
              final right = SizedBox(
                height: 200,
                child: FvHistoryChart(
                  months: mixHistory,
                  isDark: isDark,
                  money0: money0,
                ),
              );
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 4, child: left),
                    const SizedBox(width: 24),
                    Expanded(flex: 6, child: right),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [left, const SizedBox(height: 20), right],
              );
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              LegendDot(color: colors.compliment1, label: 'Fixed'),
              const SizedBox(width: 16),
              LegendDot(color: colors.compliment2, label: 'Variable'),
              const SizedBox(width: 16),
              LegendDot(color: colors.compliment3, label: 'Savings'),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoryTrendsCard extends StatelessWidget {
  final AppMode appMode;
  final List<String> trendMonthLabels;
  final List<CategoryTrend> topTrends;
  final Set<String> hiddenTrendIds;
  final bool isDark;
  final ValueChanged<String> onToggle;

  const _CategoryTrendsCard({
    required this.appMode,
    required this.trendMonthLabels,
    required this.topTrends,
    required this.hiddenTrendIds,
    required this.isDark,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Category Trends',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            appMode == AppMode.projection
                ? 'Top categories by budget (6 months)'
                : 'Actual spending by category (6 months)',
            style: TextStyle(fontSize: 14, color: colors.textSecondary),
          ),
          const SizedBox(height: 20),
          if (topTrends.isEmpty)
            Text(
              'Not enough data yet',
              style: TextStyle(color: colors.textSecondary),
            )
          else ...[
            SizedBox(
              height: 220,
              child: CategoryTrendsChart(
                monthLabels: trendMonthLabels,
                trends: [
                  for (final t in topTrends)
                    if (!hiddenTrendIds.contains(t.id)) t,
                ],
                isDark: isDark,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Tap a category to show or hide its line',
              style: TextStyle(fontSize: 12, color: colors.textSecondary),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                for (final t in topTrends)
                  InkWell(
                    onTap: () => onToggle(t.id),
                    borderRadius: BorderRadius.circular(6),
                    child: Opacity(
                      opacity: hiddenTrendIds.contains(t.id) ? 0.35 : 1,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: t.color,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            t.name,
                            style: TextStyle(
                              fontSize: 13,
                              decoration: hiddenTrendIds.contains(t.id)
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
