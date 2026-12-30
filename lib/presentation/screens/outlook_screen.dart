import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/category_color.dart';
import '../../core/utils/chart_tooltip.dart';
import '../../core/utils/money_format.dart';
import '../../domain/entities/category.dart';
import '../../domain/entities/projected_transaction.dart';
import '../analytics/analytics_shared.dart';
import '../providers/app_providers.dart';
import '../session_view_state.dart';

const _monthShort = [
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

/// Width of the row-label column in the Monthly net table, and of the
/// chart's left axis area, so the bars line up with the month columns.
const _outlookLabelWidth = 84.0;

/// Width of the Total column in the Monthly net table, and of the chart's
/// empty right axis area.
const _outlookTotalWidth = 96.0;

/// Longest period the Outlook page shows, in months.
const _maxMonths = 12;

/// Length choices: 3, 6, 12 months, or a custom end month.
const _lengthCustom = 3;

int _monthIndex(DateTime d) => d.year * 12 + (d.month - 1);

DateTime _monthFromIndex(int i) => DateTime(i ~/ 12, (i % 12) + 1);

String _monthLabel(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}';

String _shortLabel(DateTime d) =>
    "${_monthShort[d.month - 1]} '${(d.year % 100).toString().padLeft(2, '0')}";

class _MonthOutlook {
  final DateTime month;
  double income = 0;
  double expenses = 0;
  double savings = 0;

  /// Same amounts as [income], [expenses] and [savings], split by category id.
  final Map<String, double> incomeByCategory = {};
  final Map<String, double> expensesByCategory = {};
  final Map<String, double> savingsByCategory = {};

  _MonthOutlook(this.month);

  static void _add(Map<String, double> into, String key, double amount) {
    into[key] = (into[key] ?? 0) + amount;
  }

  double get net => income - expenses - savings;
}

/// Plan > Outlook: projected income, expenses, savings and net for each
/// month over a chosen period. No balances are shown here.
class OutlookScreen extends ConsumerStatefulWidget {
  const OutlookScreen({super.key});

  @override
  ConsumerState<OutlookScreen> createState() => _OutlookScreenState();
}

class _OutlookScreenState extends ConsumerState<OutlookScreen> {
  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final templatesAsync = ref.watch(projectedTransactionsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final settingsAsync = ref.watch(settingsProvider);
    final skippedIds =
        ref.watch(skippedOccurrenceIdsProvider).valueOrNull ?? <String>{};
    final service = ref.watch(projectionServiceProvider);

    return templatesAsync.when(
      data: (templates) {
        return categoriesAsync.when(
          data: (categories) {
            return settingsAsync.when(
              data: (settings) {
                String money0(double v) => formatMoney(
                  v,
                  symbol: settings.currencySymbol,
                  showSymbol: settings.showCurrencySymbol,
                  negativeFormat: settings.negativeFormat,
                  decimals: 0,
                );

                final now = DateTime.now();
                final start =
                    SessionViewState.outlookStartMonth ??
                    DateTime(now.year, now.month);
                final startIdx = _monthIndex(start);
                final lengthChoice = SessionViewState.outlookLength;

                int count;
                if (lengthChoice == _lengthCustom) {
                  final end = SessionViewState.outlookCustomEndMonth;
                  final endIdx = end == null ? startIdx + 5 : _monthIndex(end);
                  count = (endIdx - startIdx + 1).clamp(1, _maxMonths);
                } else {
                  count = switch (lengthChoice) {
                    0 => 3,
                    2 => 12,
                    _ => 6,
                  };
                }

                final savingsIds = <String>{
                  for (final c in categories)
                    if (c.isSavings) c.id,
                };
                final transferIds = <String>{
                  for (final c in categories)
                    if (c.isTransfer) c.id,
                };

                final months = <_MonthOutlook>[
                  for (int i = 0; i < count; i++)
                    _MonthOutlook(_monthFromIndex(startIdx + i)),
                ];

                final rangeStart = months.first.month;
                final last = months.last.month;
                final rangeEnd = DateTime(last.year, last.month + 1, 0);

                final occurrences = service.expand(
                  templates: templates,
                  start: rangeStart,
                  end: rangeEnd,
                );

                for (final o in occurrences) {
                  if (skippedIds.contains(o.id)) continue;
                  if (o.type == TransactionType.transfer) continue;
                  if (transferIds.contains(o.categoryId)) continue;
                  final i = _monthIndex(o.date) - startIdx;
                  if (i < 0 || i >= months.length) continue;
                  final m = months[i];
                  if (o.type == TransactionType.income) {
                    m.income += o.amount;
                    _MonthOutlook._add(
                      m.incomeByCategory,
                      o.categoryId,
                      o.amount,
                    );
                  } else if (savingsIds.contains(o.categoryId)) {
                    m.savings += o.amount;
                    _MonthOutlook._add(
                      m.savingsByCategory,
                      o.categoryId,
                      o.amount,
                    );
                  } else {
                    m.expenses += o.amount;
                    _MonthOutlook._add(
                      m.expensesByCategory,
                      o.categoryId,
                      o.amount,
                    );
                  }
                }

                final totalIncome = months.fold<double>(
                  0,
                  (s, m) => s + m.income,
                );
                final totalExpenses = months.fold<double>(
                  0,
                  (s, m) => s + m.expenses,
                );
                final totalSavings = months.fold<double>(
                  0,
                  (s, m) => s + m.savings,
                );
                final totalNet = totalIncome - totalExpenses - totalSavings;

                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(32, 8, 32, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Projected net for each month',
                        style: TextStyle(
                          fontSize: 14,
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _OutlookControls(
                        start: start,
                        count: count,
                        lengthChoice: lengthChoice,
                        endMonth: last,
                        onChanged: () => setState(() {}),
                      ),
                      const SizedBox(height: 16),
                      _OutlookSummary(
                        income: totalIncome,
                        expenses: totalExpenses,
                        savings: totalSavings,
                        net: totalNet,
                        money0: money0,
                        periodLabel:
                            '${_shortLabel(rangeStart)} – ${_shortLabel(last)}',
                      ),
                      const SizedBox(height: 16),
                      AnalyticsCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Monthly net',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Income minus expenses and savings for each month',
                              style: TextStyle(
                                fontSize: 14,
                                color: colors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 20),
                            SizedBox(
                              height: 240,
                              child: _OutlookBarChart(
                                months: months,
                                isDark: isDark,
                                money0: money0,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _OutlookTable(months: months, money0: money0),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      AnalyticsCard(
                        child: _OutlookCategoryCard(
                          months: months,
                          categories: categories,
                          money0: money0,
                        ),
                      ),
                    ],
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, s) => Center(child: Text('Error: $e')),
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, s) => Center(child: Text('Error: $e')),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, s) => Center(child: Text('Error: $e')),
    );
  }
}

class _OutlookControls extends StatelessWidget {
  final DateTime start;
  final int count;
  final int lengthChoice;
  final DateTime endMonth;
  final VoidCallback onChanged;

  const _OutlookControls({
    required this.start,
    required this.count,
    required this.lengthChoice,
    required this.endMonth,
    required this.onChanged,
  });

  void _setStart(DateTime next) {
    final nextStart = DateTime(next.year, next.month);
    SessionViewState.outlookStartMonth = nextStart;
    // Keep a custom end on or after the new start, and within 12 months.
    final end = SessionViewState.outlookCustomEndMonth;
    if (end != null) {
      final s = _monthIndex(nextStart);
      final e = _monthIndex(end).clamp(s, s + _maxMonths - 1);
      SessionViewState.outlookCustomEndMonth = _monthFromIndex(e);
    }
    onChanged();
  }

  void _setEnd(DateTime next) {
    final s = _monthIndex(start);
    final e = _monthIndex(next).clamp(s, s + _maxMonths - 1);
    SessionViewState.outlookCustomEndMonth = _monthFromIndex(e);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final custom = lengthChoice == _lengthCustom;
    final startIdx = _monthIndex(start);
    final endIdx = _monthIndex(endMonth);

    Widget label(String text) => Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: colors.textSecondary,
      ),
    );

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        label('Start'),
        IconButton(
          tooltip: 'Previous month',
          onPressed: () => _setStart(DateTime(start.year, start.month - 1)),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        SizedBox(
          width: 72,
          child: Text(
            _monthLabel(start),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
        IconButton(
          tooltip: 'Next month',
          onPressed: () => _setStart(DateTime(start.year, start.month + 1)),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
        const SizedBox(width: 16),
        label('Length'),
        _LengthToggle(
          choice: lengthChoice,
          onChanged: (c) {
            if (c == _lengthCustom &&
                SessionViewState.outlookCustomEndMonth == null) {
              // Start Custom from the period currently shown.
              SessionViewState.outlookCustomEndMonth = endMonth;
            }
            SessionViewState.outlookLength = c;
            onChanged();
          },
        ),
        if (custom) ...[
          const SizedBox(width: 16),
          label('End'),
          IconButton(
            tooltip: 'Earlier end month',
            onPressed: endIdx > startIdx
                ? () => _setEnd(DateTime(endMonth.year, endMonth.month - 1))
                : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          SizedBox(
            width: 72,
            child: Text(
              _monthLabel(endMonth),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            tooltip: 'Later end month (up to 12 months)',
            onPressed: endIdx < startIdx + _maxMonths - 1
                ? () => _setEnd(DateTime(endMonth.year, endMonth.month + 1))
                : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          Text(
            '$count ${count == 1 ? 'month' : 'months'}',
            style: TextStyle(fontSize: 13, color: colors.textSecondary),
          ),
        ],
      ],
    );
  }
}

class _LengthToggle extends StatelessWidget {
  final int choice;
  final ValueChanged<int> onChanged;

  const _LengthToggle({required this.choice, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    const labels = ['3 months', '6 months', '12 months', 'Custom'];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < labels.length; i++)
            GestureDetector(
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: choice == i ? colors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: choice == i ? Colors.white : colors.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OutlookSummary extends StatelessWidget {
  final double income;
  final double expenses;
  final double savings;
  final double net;
  final String Function(double) money0;
  final String periodLabel;

  const _OutlookSummary({
    required this.income,
    required this.expenses,
    required this.savings,
    required this.net,
    required this.money0,
    required this.periodLabel,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    Widget tile(String title, String value, Color? color, String tooltip) {
      return Expanded(
        child: Tooltip(
          message: tooltip,
          waitDuration: const Duration(milliseconds: 400),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 13, color: colors.textSecondary),
                ),
                const SizedBox(height: 6),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: color ?? colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final netZero = net.abs() < 0.005;
    final netText = netZero
        ? '—'
        : '${net > 0 ? '+' : '−'}${money0(net.abs())}';
    final netColor = netZero
        ? colors.textSecondary
        : (net > 0 ? colors.successColor : colors.dangerColor);

    String plain(double v) => v.abs() < 0.005 ? '—' : money0(v);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Whole period · $periodLabel',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            tile(
              'Income',
              plain(income),
              null,
              'Projected income in this period (skipped ignored).',
            ),
            const SizedBox(width: 12),
            tile(
              'Expenses',
              plain(expenses),
              null,
              'Projected expenses in this period, not counting savings (skipped ignored).',
            ),
            const SizedBox(width: 12),
            tile(
              'Savings',
              plain(savings),
              null,
              'Projected savings in this period (skipped ignored).',
            ),
            const SizedBox(width: 12),
            tile(
              'Net',
              netText,
              netColor,
              'Income minus expenses and savings for this period.',
            ),
          ],
        ),
      ],
    );
  }
}

class _OutlookBarChart extends StatelessWidget {
  final List<_MonthOutlook> months;
  final bool isDark;
  final String Function(double) money0;

  const _OutlookBarChart({
    required this.months,
    required this.isDark,
    required this.money0,
  });

  /// Small margin above the tallest positive bar (and below the lowest
  /// negative bar) so the bars don't touch the edges of the chart.
  static const _headroom = 8.0;

  static bool _zero(double v) => v.abs() < 0.005;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    double maxV = 0;
    double minV = 0;
    for (final m in months) {
      if (m.net > maxV) maxV = m.net;
      if (m.net < minV) minV = m.net;
    }
    final anyPos = maxV >= 0.005;
    final anyNeg = minV <= -0.005;
    if (!anyPos && !anyNeg) maxV = 100;
    final barWidth = months.length <= 3
        ? 60.0
        : (months.length <= 6 ? 44.0 : 28.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        // Pick maxY and minY so the space above the highest bar (and below
        // the lowest) is a small margin, whatever the amounts are.
        final baseMax = anyPos ? maxV : (anyNeg ? 0.0 : maxV);
        final baseMin = anyNeg ? minV : 0.0;
        final topFrac = height > 0 ? _headroom / height : 0.0;
        final bottomFrac = anyNeg && height > 0
            ? _headroom / height
            : 0.0;
        final span = (baseMax - baseMin) / (1 - topFrac - bottomFrac);
        final maxY = baseMax + topFrac * span;
        final minY = baseMin - bottomFrac * span;

        return BarChart(
          BarChartData(
            maxY: maxY,
            minY: minY,
            // Equal-width bars with spaceAround put each bar at the centre
            // of an equal slot, matching the month columns in the table.
            alignment: BarChartAlignment.spaceAround,
            barTouchData: BarTouchData(
              enabled: true,
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => colors.surfaceElevated,
                tooltipBorder: BorderSide(
                  color: colors.border,
                  width: ChartTooltipStyle.borderWidth,
                ),
                tooltipRoundedRadius: ChartTooltipStyle.radius,
                fitInsideVertically: true,
                fitInsideHorizontally: true,
                getTooltipItem: (group, groupIndex, rod, rodIndex) {
                  if (groupIndex < 0 || groupIndex >= months.length) {
                    return null;
                  }
                  final m = months[groupIndex];
                  final net = m.net;
                  final netText = _zero(net)
                      ? '—'
                      : '${net > 0 ? '+' : '−'}${money0(net.abs())}';
                  return BarTooltipItem(
                    '${_monthLabel(m.month)}\n'
                    'Income ${money0(m.income)}\n'
                    'Expenses ${money0(m.expenses)}\n'
                    'Savings ${money0(m.savings)}\n'
                    'Net $netText',
                    ChartTooltipStyle.text(colors.textPrimary),
                  );
                },
              ),
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              // Empty right titles reserve the same width as the table's
              // Total column, so the plot lines up with the month columns.
              rightTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: _outlookTotalWidth,
                  getTitlesWidget: (value, meta) => const SizedBox.shrink(),
                ),
              ),
              // No value labels on the left; the empty area keeps the
              // same width as the table's row-label column.
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: _outlookLabelWidth,
                  getTitlesWidget: (value, meta) => const SizedBox.shrink(),
                ),
              ),
              // Month labels are drawn by the table below, under each bar.
              bottomTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
            ),
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              getDrawingHorizontalLine: (value) => FlLine(
                color: isDark
                    ? Colors.white.withValues(
                        alpha: value == 0 ? 0.18 : 0.06,
                      )
                    : Colors.black.withValues(
                        alpha: value == 0 ? 0.18 : 0.06,
                      ),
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
                      fromY: 0,
                      toY: _zero(months[i].net) ? 0 : months[i].net,
                      width: barWidth,
                      color: months[i].net >= 0
                          ? colors.successColor
                          : colors.dangerColor,
                      borderRadius: months[i].net >= 0
                          ? const BorderRadius.vertical(
                              top: Radius.circular(4),
                            )
                          : const BorderRadius.vertical(
                              bottom: Radius.circular(4),
                            ),
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Thin vertical line on the left of the Total column of an Outlook table,
/// starting at the month / Total header row.
class _OutlookTotalBand extends StatelessWidget {
  final Widget child;

  const _OutlookTotalBand({required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Stack(
      children: [
        Positioned(
          top: 0,
          bottom: 0,
          right: 0,
          width: _outlookTotalWidth,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: colors.border, width: 1)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: child,
        ),
      ],
    );
  }
}

class _OutlookTable extends StatelessWidget {
  final List<_MonthOutlook> months;
  final String Function(double) money0;

  const _OutlookTable({required this.months, required this.money0});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    const labelWidth = _outlookLabelWidth;
    const totalWidth = _outlookTotalWidth;

    // Month values are centred in their column so they sit under the
    // centre of the matching bar.
    Widget cell(
      String text, {
      Color? color,
      FontWeight weight = FontWeight.w500,
      double size = 13,
    }) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            text,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: size,
              fontWeight: weight,
              color: color ?? colors.textPrimary,
            ),
          ),
        ),
      );
    }

    Widget totalCell(
      String text, {
      Color? color,
      FontWeight weight = FontWeight.w700,
    }) {
      return SizedBox(
        width: totalWidth,
        child: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Text(
            text,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: weight,
              color: color ?? colors.textPrimary,
            ),
          ),
        ),
      );
    }

    Widget rowLabel(String text, {bool bold = false}) => SizedBox(
      width: labelWidth,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          color: bold ? colors.textPrimary : colors.textSecondary,
        ),
      ),
    );

    Widget plainRow(String label, double Function(_MonthOutlook) pick) {
      final total = months.fold<double>(0, (s, m) => s + pick(m));
      return Row(
        children: [
          rowLabel(label),
          for (final m in months)
            cell(
              pick(m).abs() < 0.005 ? '—' : money0(pick(m)),
              color: pick(m).abs() < 0.005 ? colors.textSecondary : null,
            ),
          totalCell(
            total.abs() < 0.005 ? '—' : money0(total),
            color: total.abs() < 0.005 ? colors.textSecondary : null,
          ),
        ],
      );
    }

    (String, Color) netText(double raw) {
      final d = raw.abs() < 0.005 ? 0.0 : raw;
      if (d == 0) return ('—', colors.textSecondary);
      return (
        '${d > 0 ? '+' : '−'}${money0(d.abs())}',
        d > 0 ? colors.successColor : colors.dangerColor,
      );
    }

    final totalNet = months.fold<double>(0, (s, m) => s + m.net);

    return _OutlookTotalBand(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(width: labelWidth),
              for (final m in months)
                cell(
                  _shortLabel(m.month),
                  color: colors.textSecondary,
                  weight: FontWeight.w600,
                  size: 12,
                ),
              SizedBox(
                width: totalWidth,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(
                    'Total',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          plainRow('Income', (m) => m.income),
          const SizedBox(height: 4),
          plainRow('Expenses', (m) => m.expenses),
          const SizedBox(height: 4),
          plainRow('Savings', (m) => m.savings),
          Divider(
            height: 16,
            color: colors.border,
          ),
          Row(
            children: [
              rowLabel('Net', bold: true),
              for (final m in months)
                () {
                  final (text, color) = netText(m.net);
                  return cell(text, color: color, weight: FontWeight.w700);
                }(),
              () {
                final (text, color) = netText(totalNet);
                return totalCell(text, color: color);
              }(),
            ],
          ),
        ],
      ),
    );
  }
}

/// One category row in the By category card.
class _CategoryLine {
  final String name;
  final CategoryColor color;
  final List<double> values;

  _CategoryLine({
    required this.name,
    required this.color,
    required this.values,
  });

  double get total => values.fold<double>(0, (s, v) => s + v);
}

/// Second Outlook card: Income, Expenses and Savings for each month, each
/// broken down by category. Built from the same per-month amounts as the
/// Monthly net card, so the section totals match its rows.
class _OutlookCategoryCard extends StatefulWidget {
  final List<_MonthOutlook> months;
  final List<Category> categories;
  final String Function(double) money0;

  const _OutlookCategoryCard({
    required this.months,
    required this.categories,
    required this.money0,
  });

  @override
  State<_OutlookCategoryCard> createState() => _OutlookCategoryCardState();
}

class _OutlookCategoryCardState extends State<_OutlookCategoryCard> {
  List<_MonthOutlook> get months => widget.months;
  List<Category> get categories => widget.categories;
  String Function(double) get money0 => widget.money0;

  static bool _zero(double v) => v.abs() < 0.005;

  List<_CategoryLine> _lines(
    Map<String, double> Function(_MonthOutlook) pick,
    Map<String, Category> byId,
    Color fallback,
  ) {
    // Unknown or missing category ids are grouped as one "Uncategorized".
    const unknownKey = '\u0000uncategorized';
    final keys = <String>{};
    for (final m in months) {
      keys.addAll(pick(m).keys);
    }

    final grouped = <String, List<double>>{};
    for (final key in keys) {
      final known = byId.containsKey(key);
      final groupKey = known ? key : unknownKey;
      final values = grouped.putIfAbsent(
        groupKey,
        () => List<double>.filled(months.length, 0),
      );
      for (int i = 0; i < months.length; i++) {
        values[i] += pick(months[i])[key] ?? 0;
      }
    }

    final lines = <_CategoryLine>[];
    grouped.forEach((key, values) {
      // Only categories with a projected amount somewhere in the period.
      if (values.every(_zero) &&
          _zero(values.fold<double>(0, (s, v) => s + v))) {
        return;
      }
      final cat = key == unknownKey ? null : byId[key];
      lines.add(
        _CategoryLine(
          name: cat?.name ?? 'Uncategorized',
          color: CategoryColor.parse(cat?.color ?? '', fallback: fallback),
          values: values,
        ),
      );
    });

    lines.sort((a, b) {
      final byTotal = b.total.compareTo(a.total);
      if (byTotal != 0) return byTotal;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return lines;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    const labelWidth = _outlookLabelWidth;
    const totalWidth = _outlookTotalWidth;
    final byId = <String, Category>{for (final c in categories) c.id: c};

    final incomeLines = _lines((m) => m.incomeByCategory, byId, colors.primary);
    final expenseLines = _lines(
      (m) => m.expensesByCategory,
      byId,
      colors.primary,
    );
    final savingsLines = _lines(
      (m) => m.savingsByCategory,
      byId,
      colors.primary,
    );

    String plain(double v) => _zero(v) ? '—' : money0(v);
    Color? plainColor(double v) => _zero(v) ? colors.textSecondary : null;

    Widget monthCell(double v, {bool bold = false, bool dimmed = false}) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            plain(v),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: dimmed
                  ? colors.textSecondary
                  : plainColor(v) ?? colors.textPrimary,
            ),
          ),
        ),
      );
    }

    Widget totalCell(double v) {
      return SizedBox(
        width: totalWidth,
        child: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Text(
            plain(v),
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: plainColor(v) ?? colors.textPrimary,
            ),
          ),
        ),
      );
    }

    Widget sectionRow(
      String label,
      double Function(_MonthOutlook) pick,
      bool canToggle,
    ) {
      final total = months.fold<double>(0, (s, m) => s + pick(m));
      final expanded = SessionViewState.outlookExpandedSections.contains(label);
      final row = Row(
        children: [
          SizedBox(
            width: labelWidth,
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                if (canToggle)
                  AnimatedRotation(
                    turns: expanded ? 0.25 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: colors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          for (final m in months) monthCell(pick(m), bold: true),
          totalCell(total),
        ],
      );
      if (!canToggle) return row;

      // The card paints its own background, which would hide the ripple.
      return Semantics(
        expanded: expanded,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: () => setState(() {
              if (expanded) {
                SessionViewState.outlookExpandedSections.remove(label);
              } else {
                SessionViewState.outlookExpandedSections.add(label);
              }
            }),
            child: row,
          ),
        ),
      );
    }

    Widget categoryRow(_CategoryLine line) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            SizedBox(
              width: labelWidth,
              child: Tooltip(
                message: line.name,
                waitDuration: const Duration(milliseconds: 400),
                child: Row(
                  children: [
                    const SizedBox(width: 10),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: line.color.decoration(),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        line.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
            ),
            for (int i = 0; i < line.values.length; i++)
              monthCell(
                line.values[i],
                // Dim amounts that read the same as the previous month.
                dimmed:
                    i > 0 &&
                    plain(line.values[i]) == plain(line.values[i - 1]),
              ),
            totalCell(line.total),
          ],
        ),
      );
    }

    List<Widget> section(
      String label,
      double Function(_MonthOutlook) pick,
      List<_CategoryLine> lines,
    ) {
      final canToggle = lines.isNotEmpty;
      final expanded =
          canToggle && SessionViewState.outlookExpandedSections.contains(label);
      return [
        sectionRow(label, pick, canToggle),
        if (canToggle)
          AnimatedSize(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: expanded
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final line in lines) categoryRow(line),
                    ],
                  )
                : const SizedBox(width: double.infinity, height: 0),
          ),
      ];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'By category',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Text(
          'Where income comes from and where it goes each month. '
          'Select a section to see its categories; grey amounts match the month before.',
          style: TextStyle(fontSize: 14, color: colors.textSecondary),
        ),
        const SizedBox(height: 20),
        _OutlookTotalBand(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const SizedBox(width: labelWidth),
                  for (final m in months)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Text(
                          _shortLabel(m.month),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  SizedBox(
                    width: totalWidth,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Text(
                        'Total',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ...section('Income', (m) => m.income, incomeLines),
              Divider(
                height: 16,
                color: colors.border,
              ),
              ...section('Expenses', (m) => m.expenses, expenseLines),
              Divider(
                height: 16,
                color: colors.border,
              ),
              ...section('Savings', (m) => m.savings, savingsLines),
            ],
          ),
        ),
      ],
    );
  }
}
