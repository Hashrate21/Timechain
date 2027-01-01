import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/category_color.dart';
import '../../domain/entities/account.dart';
import '../../domain/entities/actual_transaction.dart';
import '../../domain/entities/projected_transaction.dart';
import '../../core/utils/chart_tooltip.dart';

// ─── enums ───────────────────────────────────────────────────────────

enum CategoryView { share, treemap, ranked }

enum AnalyticsTab { budget, activity, comparison }

// ─── models ──────────────────────────────────────────────────────────

class Segment {
  final String id;
  final String name;
  final double amount;
  final Color color;

  Segment({
    required this.id,
    required this.name,
    required this.amount,
    required this.color,
  });
}

class BudgetRow {
  final String id;
  final String name;
  final double spent;
  final double budget;
  final CategoryColor catColor;

  BudgetRow({
    required this.id,
    required this.name,
    required this.spent,
    required this.budget,
    required this.catColor,
  });
}

class MonthCompare {
  final String label;
  final double projected;
  final double actual;

  MonthCompare({
    required this.label,
    required this.projected,
    required this.actual,
  });
}

class CategoryTrend {
  final String id;
  final String name;
  final Color color;
  final List<double> monthly;

  CategoryTrend({
    required this.id,
    required this.name,
    required this.color,
    required this.monthly,
  });
}

/// One expense category's spending and effective budget for each of the
/// 6 trend months, used by the Category budget history card.
class CategoryBudgetHistory {
  final String id;
  final String name;
  final Color color;
  final List<double> spent;

  /// Effective budget per month (manual Set wins, otherwise projection
  /// when that is the default). Null when the category has no budget.
  final List<double?> budget;

  CategoryBudgetHistory({
    required this.id,
    required this.name,
    required this.color,
    required this.spent,
    required this.budget,
  });

  double get totalSpent => spent.fold<double>(0, (s, v) => s + v);
}

class CombinedRow {
  final String id;
  final String name;
  final double projected;
  final double actual;
  final double budget;
  final Color color;

  CombinedRow({
    required this.id,
    required this.name,
    required this.projected,
    required this.actual,
    required this.budget,
    required this.color,
  });
}

class FvMonth {
  final DateTime date;
  final String label;
  final double fixed;
  final double variable;
  final double savings;
  double get total => fixed + variable + savings;

  const FvMonth({
    required this.date,
    required this.label,
    required this.fixed,
    required this.variable,
    this.savings = 0,
  });
}

class DescAgg {
  final String label;
  final double amount;
  const DescAgg({required this.label, required this.amount});
}

class DescSlice {
  final String id;
  final String label;
  final double amount;
  final Color color;
  final List<DescSlice> otherParts;

  const DescSlice({
    required this.id,
    required this.label,
    required this.amount,
    required this.color,
    this.otherParts = const [],
  });
}

class DetailCatOption {
  final String id;
  final String name;
  final double total;
  final int distinctCount;
  final int txCount;

  const DetailCatOption({
    required this.id,
    required this.name,
    required this.total,
    required this.distinctCount,
    required this.txCount,
  });
}

class NetTransferRow {
  final String accountId;
  final String name;
  final bool isUntracked;
  final double inflow;
  final double outflow;
  double get net => inflow - outflow;

  NetTransferRow({
    required this.accountId,
    required this.name,
    required this.isUntracked,
    required this.inflow,
    required this.outflow,
  });
}

// ─── helpers ─────────────────────────────────────────────────────────

String truncate12(String s) {
  final t = s.trim();
  if (t.length <= 12) return t;
  return '${t.substring(0, 11)}…';
}

List<NetTransferRow> buildNetTransfers({
  required List<ActualTransaction> transactions,
  required List<Account> accounts,
  required int year,
  required int month,
}) {
  final start = DateTime(year, month, 1);
  final end = DateTime(year, month + 1, 0);
  final byId = <String, ({double inflow, double outflow})>{};

  for (final t in transactions) {
    if (t.type != TransactionType.transfer) continue;
    final d = DateTime(t.date.year, t.date.month, t.date.day);
    if (d.isBefore(start) || d.isAfter(end)) continue;

    final cur = byId[t.accountId] ?? (inflow: 0.0, outflow: 0.0);
    if (t.amount >= 0) {
      byId[t.accountId] = (inflow: cur.inflow + t.amount, outflow: cur.outflow);
    } else {
      byId[t.accountId] = (
        inflow: cur.inflow,
        outflow: cur.outflow + t.amount.abs(),
      );
    }
  }

  final nameOf = {for (final a in accounts) a.id: a};
  final rows = <NetTransferRow>[];

  for (final e in byId.entries) {
    final acc = nameOf[e.key];
    rows.add(
      NetTransferRow(
        accountId: e.key,
        name: acc?.name ?? 'Unknown',
        isUntracked: acc?.isUntracked ?? false,
        inflow: e.value.inflow,
        outflow: e.value.outflow,
      ),
    );
  }

  rows.sort((a, b) => b.net.abs().compareTo(a.net.abs()));
  return rows;
}

const _analyticsMonthShortNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String analyticsMonthShort(int month) => _analyticsMonthShortNames[month - 1];

String analyticsYearMonth(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}';

String analyticsMonthRange(List<DateTime> months) => months.isEmpty
    ? ''
    : '${analyticsYearMonth(months.first)} – ${analyticsYearMonth(months.last)}';

List<String> analyticsAxisMonths(List<DateTime> months) {
  if (months.isEmpty) return [];
  final crossesYear = months.first.year != months.last.year;
  return [
    for (final d in months)
      crossesYear && d.month == 1
          ? "Jan '${(d.year % 100).toString().padLeft(2, '0')}"
          : analyticsMonthShort(d.month),
  ];
}

DateTime analyticsParseMonth(String ym) {
  final parts = ym.split('-');
  return DateTime(int.parse(parts[0]), int.parse(parts[1]));
}

// ─── shared chrome ───────────────────────────────────────────────────

class AnalyticsCard extends StatelessWidget {
  final Widget child;
  const AnalyticsCard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: child,
    );
  }
}

class AnalyticsTabBar extends StatelessWidget {
  final AnalyticsTab tab;
  final bool showActivity;
  final bool showComparison;
  final ValueChanged<AnalyticsTab> onChanged;

  const AnalyticsTabBar({
    super.key,
    required this.tab,
    required this.showActivity,
    required this.showComparison,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    Widget chip(String label, AnalyticsTab value) {
      final selected = tab == value;
      return GestureDetector(
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? colors.primary : colors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? colors.primary : colors.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : colors.textSecondary,
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        chip('Budget', AnalyticsTab.budget),
        if (showActivity) ...[
          const SizedBox(width: 8),
          chip('Activity', AnalyticsTab.activity),
        ],
        if (showComparison) ...[
          const SizedBox(width: 8),
          chip('Comparison', AnalyticsTab.comparison),
        ],
      ],
    );
  }
}

class ViewToggle extends StatelessWidget {
  final CategoryView view;
  final bool showRanked;
  final ValueChanged<CategoryView> onChanged;

  const ViewToggle({
    super.key,
    required this.view,
    required this.showRanked,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ToggleChip(
            label: 'Bar',
            selected: view == CategoryView.share,
            onTap: () => onChanged(CategoryView.share),
          ),
          _ToggleChip(
            label: 'Treemap',
            selected: view == CategoryView.treemap,
            onTap: () => onChanged(CategoryView.treemap),
          ),
          if (showRanked)
            _ToggleChip(
              label: 'Ranked',
              selected: view == CategoryView.ranked,
              onTap: () => onChanged(CategoryView.ranked),
            ),
        ],
      ),
    );
  }
}

class _ToggleChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ToggleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? colors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const LegendDot({super.key, required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}

class ProportionalBar extends StatelessWidget {
  final List<Segment> segments;
  final double total;
  final String? selectedId;
  final String? hoveredId;
  final String Function(double) money0;
  final ValueChanged<String?> onHover;
  final ValueChanged<String> onTap;

  const ProportionalBar({
    super.key,
    required this.segments,
    required this.total,
    required this.selectedId,
    required this.hoveredId,
    required this.money0,
    required this.onHover,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final s in segments)
              Expanded(
                flex: () {
                  final f = (s.amount / total * 10000).round();
                  return f < 1 ? 1 : f;
                }(),
                child: Tooltip(
                  waitDuration: const Duration(milliseconds: 400),
                  padding: EdgeInsets.zero,
                  decoration: const BoxDecoration(color: Colors.transparent),
                  richMessage: WidgetSpan(
                    child: ChartTooltipBody(
                      fill: AppColors.of(context).surfaceElevated,
                      accent: s.color,
                      rows: [
                        (
                          s.name,
                          total > 0
                              ? '${money0(s.amount)}  (${(s.amount / total * 100).round()}%)'
                              : money0(s.amount),
                        ),
                      ],
                    ),
                  ),
                  child: MouseRegion(
                    onEnter: (_) => onHover(s.id),
                    onExit: (_) => onHover(null),
                    child: GestureDetector(
                      onTap: () => onTap(s.id),
                      child: ColoredBox(
                        color: () {
                          if (selectedId == null) {
                            if (hoveredId == null || hoveredId == s.id) {
                              return s.color;
                            }
                            return s.color.withValues(alpha: 0.35);
                          }
                          if (selectedId == s.id) return s.color;
                          return s.color.withValues(alpha: 0.28);
                        }(),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class SegmentLegend extends StatelessWidget {
  final List<Segment> segments;
  final double total;
  final String? selectedId;
  final String Function(double) money0;
  final ValueChanged<String> onTap;

  const SegmentLegend({
    super.key,
    required this.segments,
    required this.total,
    required this.selectedId,
    required this.money0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        for (final s in segments)
          InkWell(
            onTap: () => onTap(s.id),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: s.color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  total > 0
                      ? '${s.name}  ${money0(s.amount)}  (${(s.amount / total * 100).round()}%)'
                      : '${s.name}  ${money0(s.amount)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selectedId == s.id
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: selectedId == null || selectedId == s.id
                        ? null
                        : colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class RankedSpendBars extends StatelessWidget {
  final List<Segment> segments;
  final double total;
  final String? selectedId;
  final String? hoveredId;
  final String Function(double) money0;
  final bool isDark;
  final ValueChanged<String?> onHover;
  final ValueChanged<String> onTap;

  const RankedSpendBars({
    super.key,
    required this.segments,
    required this.total,
    required this.selectedId,
    required this.hoveredId,
    required this.money0,
    required this.isDark,
    required this.onHover,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (segments.isEmpty) return const SizedBox.shrink();

    double maxY = 0;
    for (final s in segments) {
      if (s.amount > maxY) maxY = s.amount;
    }
    if (maxY <= 0) maxY = 100;
    maxY *= 1.18;

    final barWidth = segments.length <= 5
        ? 100.0
        : segments.length <= 8
        ? 80.0
        : segments.length <= 12
        ? 50.0
        : 30.0;

    return BarChart(
      BarChartData(
        maxY: maxY,
        minY: 0,
        alignment: BarChartAlignment.spaceEvenly,
        barTouchData: BarTouchData(
          enabled: true,
          handleBuiltInTouches: true,
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => AppColors.of(context).surfaceElevated,
            tooltipBorder: BorderSide(
              color: colors.border,
              width: ChartTooltipStyle.borderWidth,
            ),
            tooltipRoundedRadius: ChartTooltipStyle.radius,
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              if (groupIndex < 0 || groupIndex >= segments.length) {
                return null;
              }
              final s = segments[groupIndex];
              final pct = total > 0 ? (s.amount / total * 100).round() : 0;
              return BarTooltipItem(
                '${s.name}\n${money0(s.amount)}  ($pct%)',
                ChartTooltipStyle.text(s.color),
              );
            },
          ),
          touchCallback: (event, response) {
            if (response == null || response.spot == null) {
              if (event is FlPointerExitEvent || event is FlTapUpEvent) {
                onHover(null);
              }
              return;
            }
            final idx = response.spot!.touchedBarGroupIndex;
            if (idx < 0 || idx >= segments.length) return;
            final id = segments[idx].id;
            if (event is FlPointerHoverEvent ||
                event is FlLongPressMoveUpdate) {
              onHover(id);
            }
            if (event is FlTapUpEvent) {
              onTap(id);
            }
          },
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              getTitlesWidget: (value, meta) {
                if (value == 0 || value >= meta.max) {
                  return const SizedBox.shrink();
                }
                final label = value.abs() >= 1000
                    ? '${(value / 1000).toStringAsFixed(0)}k'
                    : value.toInt().toString();
                return Text(
                  label,
                  style: TextStyle(fontSize: 10, color: colors.textSecondary),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= segments.length) {
                  return const SizedBox.shrink();
                }
                final name = segments[i].name;
                final short = name.length <= 8
                    ? name
                    : '${name.substring(0, 7)}…';
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    short,
                    style: TextStyle(
                      fontSize: 10,
                      color: colors.textSecondary,
                      fontWeight: selectedId == segments[i].id
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (value) => FlLine(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        barGroups: [
          for (int i = 0; i < segments.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: segments[i].amount,
                  width: barWidth,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                  color: () {
                    final s = segments[i];
                    if (selectedId == null) {
                      if (hoveredId == null || hoveredId == s.id) {
                        return s.color;
                      }
                      return s.color.withValues(alpha: 0.35);
                    }
                    if (selectedId == s.id) return s.color;
                    return s.color.withValues(alpha: 0.28);
                  }(),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class DescRankedBars extends StatelessWidget {
  final List<DescSlice> slices;
  final double total;
  final String? selectedId;
  final String? hoveredId;
  final String Function(double) money0;
  final ValueChanged<String?> onHover;
  final ValueChanged<String> onTap;

  const DescRankedBars({
    super.key,
    required this.slices,
    required this.total,
    required this.selectedId,
    required this.hoveredId,
    required this.money0,
    required this.onHover,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final maxAmt = slices
        .map((s) => s.amount)
        .fold<double>(0, (a, b) => a > b ? a : b)
        .clamp(1.0, double.infinity);

    return Column(
      children: [
        for (final s in slices)
          Tooltip(
            waitDuration: const Duration(milliseconds: 400),
            padding: EdgeInsets.zero,
            decoration: const BoxDecoration(color: Colors.transparent),
            richMessage: WidgetSpan(
              child: ChartTooltipBody(
                title: s.id == '__other__' ? 'Other' : s.label,
                fill: colors.surfaceElevated,
                accent: s.color,
                rows: s.id == '__other__' && s.otherParts.isNotEmpty
                    ? [
                        for (final p in s.otherParts)
                          (p.label, money0(p.amount)),
                      ]
                    : [
                        (
                          money0(s.amount),
                          total > 0
                              ? '${(s.amount / total * 100).round()}%'
                              : '',
                        ),
                      ],
              ),
            ),
            child: MouseRegion(
              onEnter: (_) => onHover(s.id),
              onExit: (_) => onHover(null),
              child: InkWell(
                onTap: () => onTap(s.id),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 88,
                        child: Text(
                          truncate12(s.label),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: selectedId == s.id
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: selectedId == null || selectedId == s.id
                                ? null
                                : colors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final barW =
                                (s.amount / maxAmt) * constraints.maxWidth;
                            final dimmed =
                                (selectedId != null && selectedId != s.id) ||
                                (hoveredId != null &&
                                    selectedId == null &&
                                    hoveredId != s.id);
                            return Stack(
                              children: [
                                Container(
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: colors.border.withValues(
                                      alpha: 0.35,
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                Container(
                                  height: 16,
                                  width: barW,
                                  decoration: BoxDecoration(
                                    color: dimmed
                                        ? s.color.withValues(alpha: 0.3)
                                        : s.color,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 72,
                        child: Text(
                          total > 0
                              ? '${money0(s.amount)} ${(s.amount / total * 100).round()}%'
                              : money0(s.amount),
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: selectedId == null || selectedId == s.id
                                ? null
                                : colors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class CategoryTrendsChart extends StatelessWidget {
  final List<String> monthLabels;
  final List<CategoryTrend> trends;
  final bool isDark;

  const CategoryTrendsChart({
    super.key,
    required this.monthLabels,
    required this.trends,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (trends.isEmpty || monthLabels.isEmpty) {
      return const SizedBox.shrink();
    }
    double maxY = 0;
    for (final t in trends) {
      for (final v in t.monthly) {
        if (v > maxY) maxY = v;
      }
    }
    if (maxY <= 0) maxY = 100;
    maxY *= 1.15;

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (monthLabels.length - 1).toDouble(),
        minY: 0,
        maxY: maxY,
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => colors.surfaceElevated,
            tooltipBorder: BorderSide(
              color: colors.border,
              width: ChartTooltipStyle.borderWidth,
            ),
            tooltipRoundedRadius: ChartTooltipStyle.radius,
            getTooltipItems: (spots) {
              return spots.map((s) {
                final idx = s.barIndex;
                if (idx < 0 || idx >= trends.length) return null;
                final trend = trends[idx];
                return LineTooltipItem(
                  '${trend.name}\n${s.y.toStringAsFixed(0)}',
                  ChartTooltipStyle.text(trend.color),
                );
              }).toList();
            },
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              getTitlesWidget: (value, meta) {
                if (value == 0 || value >= meta.max) {
                  return const SizedBox.shrink();
                }
                return Text(
                  '${value.toInt()}',
                  style: TextStyle(fontSize: 10, color: colors.textSecondary),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: 1,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= monthLabels.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    monthLabels[i],
                    style: TextStyle(fontSize: 11, color: colors.textSecondary),
                  ),
                );
              },
            ),
          ),
        ),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (value) => FlLine(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          for (int i = 0; i < trends.length; i++)
            LineChartBarData(
              spots: [
                for (int m = 0; m < trends[i].monthly.length; m++)
                  FlSpot(m.toDouble(), trends[i].monthly[m]),
              ],
              isCurved: true,
              color: trends[i].color,
              barWidth: 2.5,
              isStrokeCapRound: true,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(show: false),
            ),
        ],
      ),
    );
  }
}

class ProjectedActualChart extends StatelessWidget {
  final List<MonthCompare> months;
  final bool isDark;

  const ProjectedActualChart({
    super.key,
    required this.months,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    double maxY = 0;
    for (final m in months) {
      if (m.projected > maxY) maxY = m.projected;
      if (m.actual > maxY) maxY = m.actual;
    }
    if (maxY <= 0) maxY = 100;
    maxY *= 1.15;
    const actualColor = Color(0xFFF59E0B);

    return BarChart(
      BarChartData(
        maxY: maxY,
        barTouchData: BarTouchData(
          enabled: true,
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => colors.surfaceElevated,
            tooltipBorder: BorderSide(
              color: colors.border,
              width: ChartTooltipStyle.borderWidth,
            ),
            tooltipRoundedRadius: ChartTooltipStyle.radius,
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final m = months[group.x.toInt()];
              final isProjected = rodIndex == 0;
              final value = isProjected ? m.projected : m.actual;
              final name = isProjected ? 'Projected' : 'Actual';
              final c = isProjected ? colors.primary : const Color(0xFFF59E0B);
              return BarTooltipItem(
                '$name\n${value.toStringAsFixed(0)}',
                ChartTooltipStyle.text(c),
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              getTitlesWidget: (value, meta) {
                if (value == 0 || value >= meta.max) {
                  return const SizedBox.shrink();
                }
                return Text(
                  '${value.toInt()}',
                  style: TextStyle(fontSize: 10, color: colors.textSecondary),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= months.length) {
                  return const SizedBox.shrink();
                }
                final mm = analyticsAxisMonths([
                  for (final m in months) analyticsParseMonth(m.label),
                ])[i];
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    mm,
                    style: TextStyle(fontSize: 11, color: colors.textSecondary),
                  ),
                );
              },
            ),
          ),
        ),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (value) => FlLine(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        barGroups: [
          for (int i = 0; i < months.length; i++)
            BarChartGroupData(
              x: i,
              barsSpace: 4,
              barRods: [
                BarChartRodData(
                  toY: months[i].projected,
                  color: colors.primary,
                  width: 50,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
                BarChartRodData(
                  toY: months[i].actual,
                  color: actualColor,
                  width: 50,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class FvThisMonthPanel extends StatelessWidget {
  final String monthLabel;
  final double fixed;
  final double variable;
  final double savings;
  final String Function(double) money;
  final String Function(double) money0;

  const FvThisMonthPanel({
    super.key,
    required this.monthLabel,
    required this.fixed,
    required this.variable,
    this.savings = 0,
    required this.money,
    required this.money0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final total = fixed + variable + savings;
    final fFrac = total > 0 ? (fixed / total).clamp(0.0, 1.0) : 0.0;
    final vFrac = total > 0 ? (variable / total).clamp(0.0, 1.0) : 0.0;
    final sFrac = total > 0 ? (savings / total).clamp(0.0, 1.0) : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          monthLabel,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        if (total <= 0)
          Text(
            'No projected outflows this month',
            style: TextStyle(fontSize: 14, color: colors.textSecondary),
          )
        else ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 14,
              child: Row(
                children: [
                  if (fFrac > 0)
                    Expanded(
                      flex: (fFrac * 1000).round().clamp(1, 1000),
                      child: Container(color: colors.compliment1),
                    ),
                  if (vFrac > 0)
                    Expanded(
                      flex: (vFrac * 1000).round().clamp(1, 1000),
                      child: Container(color: colors.compliment2),
                    ),
                  if (sFrac > 0)
                    Expanded(
                      flex: (sFrac * 1000).round().clamp(1, 1000),
                      child: Container(color: colors.compliment3),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Fixed ${(fFrac * 100).round()}% · Variable ${(vFrac * 100).round()}% · Savings ${(sFrac * 100).round()}%',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            'F ${money(fixed)}',
            style: TextStyle(fontSize: 12, color: colors.textSecondary),
          ),
          Text(
            'V ${money(variable)}',
            style: TextStyle(fontSize: 12, color: colors.textSecondary),
          ),
          Text(
            'S ${money(savings)}',
            style: TextStyle(fontSize: 12, color: colors.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            'Total ${money0(total)}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ],
    );
  }
}

class FvHistoryChart extends StatelessWidget {
  final List<FvMonth> months;
  final bool isDark;
  final String Function(double) money0;

  const FvHistoryChart({
    super.key,
    required this.months,
    required this.isDark,
    required this.money0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    double maxY = 0;
    for (final m in months) {
      if (m.total > maxY) maxY = m.total;
    }
    if (maxY <= 0) maxY = 100;
    maxY *= 1.15;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          analyticsMonthRange([for (final m in months) m.date]),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: BarChart(
            BarChartData(
              maxY: maxY,
              minY: 0,
              barTouchData: BarTouchData(
                enabled: true,
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => colors.surfaceElevated,
                  tooltipBorder: BorderSide(
                    color: colors.border,
                    width: ChartTooltipStyle.borderWidth,
                  ),
                  tooltipRoundedRadius: ChartTooltipStyle.radius,
                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                    if (groupIndex < 0 || groupIndex >= months.length) {
                      return null;
                    }
                    final m = months[groupIndex];
                    return BarTooltipItem(
                      '${m.label}\n'
                      'Fixed ${money0(m.fixed)}\n'
                      'Variable ${money0(m.variable)}\n'
                      'Savings ${money0(m.savings)}\n'
                      'Total ${money0(m.total)}',
                      ChartTooltipStyle.text(colors.textPrimary),
                    );
                  },
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    getTitlesWidget: (value, meta) {
                      if (value == 0 || value >= meta.max) {
                        return const SizedBox.shrink();
                      }
                      final label = value.abs() >= 1000
                          ? '${(value / 1000).toStringAsFixed(0)}k'
                          : value.toInt().toString();
                      return Text(
                        label,
                        style: TextStyle(
                          fontSize: 10,
                          color: colors.textSecondary,
                        ),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24,
                    getTitlesWidget: (value, meta) {
                      final i = value.toInt();
                      if (i < 0 || i >= months.length) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          months[i].label,
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.textSecondary,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (value) => FlLine(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.06),
                  strokeWidth: 1,
                ),
              ),
              borderData: FlBorderData(show: false),
              barGroups: [
                for (int i = 0; i < months.length; i++)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: months[i].total <= 0 ? 0 : months[i].total,
                        width: 60,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                        rodStackItems: months[i].total <= 0
                            ? const []
                            : [
                                BarChartRodStackItem(
                                  0,
                                  months[i].fixed,
                                  colors.compliment1,
                                ),
                                BarChartRodStackItem(
                                  months[i].fixed,
                                  months[i].fixed + months[i].variable,
                                  colors.compliment2,
                                ),
                                BarChartRodStackItem(
                                  months[i].fixed + months[i].variable,
                                  months[i].total,
                                  colors.compliment3,
                                ),
                              ],
                        color: months[i].total <= 0
                            ? colors.border.withValues(alpha: 0.3)
                            : Colors.transparent,
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class NetTransfersChart extends StatelessWidget {
  final List<NetTransferRow> rows;
  final String Function(double) money;
  final String Function(double) money0;

  const NetTransfersChart({
    super.key,
    required this.rows,
    required this.money,
    required this.money0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final maxAbs = rows
        .map((r) => r.net.abs())
        .fold<double>(0, (a, b) => a > b ? a : b)
        .clamp(1.0, double.infinity);

    return Column(
      children: [
        for (final r in rows)
          Tooltip(
            waitDuration: const Duration(milliseconds: 400),
            padding: EdgeInsets.zero,
            decoration: const BoxDecoration(color: Colors.transparent),
            richMessage: WidgetSpan(
              child: ChartTooltipBody(
                title: r.isUntracked ? '${r.name} · untracked' : r.name,
                fill: colors.surfaceElevated,
                accent: r.net >= 0 ? colors.successColor : colors.dangerColor,
                rows: [
                  ('In', money(r.inflow)),
                  ('Out', money(r.outflow)),
                  ('Net', money(r.net)),
                ],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 100,
                    child: Text(
                      r.isUntracked ? '${r.name} · ext' : r.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final w = constraints.maxWidth;
                        final mid = w / 2;
                        final barW = (r.net.abs() / maxAbs) * (mid - 4);

                        return SizedBox(
                          height: 22,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Positioned(
                                left: mid,
                                top: 0,
                                bottom: 0,
                                child: Container(
                                  width: 1,
                                  color: colors.border,
                                ),
                              ),
                              if (r.net < 0)
                                Positioned(
                                  right: mid,
                                  child: Container(
                                    width: barW,
                                    height: 14,
                                    decoration: BoxDecoration(
                                      color: colors.dangerColor.withValues(
                                        alpha: 0.85,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                              if (r.net > 0)
                                Positioned(
                                  left: mid,
                                  child: Container(
                                    width: barW,
                                    height: 14,
                                    decoration: BoxDecoration(
                                      color: colors.successColor.withValues(
                                        alpha: 0.85,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 72,
                    child: Text(
                      money0(r.net),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: r.net >= 0
                            ? colors.successColor
                            : colors.dangerColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class BudgetReviewMonth {
  final String label; // 'Apr'
  final int year;
  final int month;
  final double spent; // total living-cost (+ savings if flag)
  final double budget; // sum of targets only
  final double unbudgeted;

  const BudgetReviewMonth({
    required this.label,
    required this.year,
    required this.month,
    required this.spent,
    required this.budget,
    required this.unbudgeted,
  });

  double get delta => budget - spent; // + under, − over
}

// ─── Category budget history (Budget tab) ─────────────────────────────

class CategoryBudgetHistoryCard extends StatelessWidget {
  final List<String> monthLabels;
  final String monthRange;
  final List<CategoryBudgetHistory> categories;
  final Set<String> selectedIds;
  final String Function(double) money0;
  final ValueChanged<String> onToggle;

  const CategoryBudgetHistoryCard({
    super.key,
    required this.monthLabels,
    required this.monthRange,
    required this.categories,
    required this.selectedIds,
    required this.money0,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final selected = [
      for (final c in categories)
        if (selectedIds.contains(c.id)) c,
    ];

    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Category Budget History',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                monthRange,
                style: TextStyle(fontSize: 14, color: colors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Spent against budget for each category, month by month',
            style: TextStyle(fontSize: 14, color: colors.textSecondary),
          ),
          const SizedBox(height: 20),
          if (categories.isEmpty)
            Text(
              'Not enough data yet',
              style: TextStyle(color: colors.textSecondary),
            )
          else ...[
            Text(
              'Tap a category to add or remove it from the comparison',
              style: TextStyle(fontSize: 11, color: colors.textSecondary),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                for (final c in categories)
                  InkWell(
                    onTap: () => onToggle(c.id),
                    borderRadius: BorderRadius.circular(6),
                    child: Opacity(
                      opacity: selectedIds.contains(c.id) ? 1 : 0.35,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: c.color,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(c.name, style: const TextStyle(fontSize: 13)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            LayoutBuilder(
              builder: (context, box) {
                const gap = 16.0;
                const minBlock = 440.0;
                final perRow = box.maxWidth >= minBlock * 2 + gap ? 2 : 1;
                final blockWidth = perRow == 2
                    ? (box.maxWidth - gap) / 2
                    : box.maxWidth;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final c in selected)
                      SizedBox(
                        width: blockWidth,
                        child: CategoryBudgetHistoryBlock(
                          category: c,
                          monthLabels: monthLabels,
                          money0: money0,
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class CategoryBudgetHistoryBlock extends StatelessWidget {
  final CategoryBudgetHistory category;
  final List<String> monthLabels;
  final String Function(double) money0;

  const CategoryBudgetHistoryBlock({
    super.key,
    required this.category,
    required this.monthLabels,
    required this.money0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    const labelWidth = 84.0;

    Widget cell(
      String text, {
      Color? color,
      FontWeight weight = FontWeight.w500,
      double size = 13,
    }) {
      return Expanded(
        child: Text(
          text,
          textAlign: TextAlign.right,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: size,
            fontWeight: weight,
            color: color ?? colors.textPrimary,
          ),
        ),
      );
    }

    Widget rowLabel(String text) => SizedBox(
      width: labelWidth,
      child: Text(
        text,
        style: TextStyle(fontSize: 13, color: colors.textSecondary),
      ),
    );

    final n = monthLabels.length;
    double spentAt(int i) => i < category.spent.length ? category.spent[i] : 0;
    double? budgetAt(int i) =>
        i < category.budget.length ? category.budget[i] : null;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: category.color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  category.name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const SizedBox(width: labelWidth),
              for (final label in monthLabels)
                cell(
                  label,
                  color: colors.textSecondary,
                  weight: FontWeight.w600,
                  size: 12,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              rowLabel('Spent'),
              for (var i = 0; i < n; i++)
                cell(
                  spentAt(i).abs() < 0.005 ? '—' : money0(spentAt(i)),
                  color: spentAt(i).abs() < 0.005 ? colors.textSecondary : null,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              rowLabel('Budget'),
              for (var i = 0; i < n; i++)
                cell(
                  budgetAt(i) == null || budgetAt(i)!.abs() < 0.005
                      ? '—'
                      : money0(budgetAt(i)!),
                  color: budgetAt(i) == null || budgetAt(i)!.abs() < 0.005
                      ? colors.textSecondary
                      : null,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              rowLabel('Over/Under'),
              for (var i = 0; i < n; i++)
                () {
                  // No budget counts as 0, so spending with no budget shows as over.
                  final b = budgetAt(i) ?? 0;
                  final raw = b - spentAt(i);
                  final d = raw.abs() < 0.005 ? 0.0 : raw;
                  final color = d == 0
                      ? colors.textPrimary
                      : (d > 0 ? colors.successColor : colors.dangerColor);
                  final text = d == 0
                      ? '—'
                      : '${d > 0 ? '+' : '−'}${money0(d.abs())}';
                  return cell(text, color: color, weight: FontWeight.w700);
                }(),
            ],
          ),
        ],
      ),
    );
  }
}
