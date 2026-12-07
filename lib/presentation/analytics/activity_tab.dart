import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/app_settings.dart';
import '../widgets/category_treemap.dart';
import 'analytics_shared.dart';
import '../../domain/entities/actual_transaction.dart';
import '../../domain/entities/account.dart';
import '../../core/utils/chart_tooltip.dart';

class ActivityTab extends StatefulWidget {
  final String monthLabel;
  final AppMode appMode;
  final bool isDark;

  final String Function(double) money;
  final String Function(double) money0;

  // Actual spending by category
  final List<Segment> spendSegments;
  final double spendTotal;
  final Map<String, double> spent;

  // Spending detail
  final List<DetailCatOption> detailCategoryOptions;
  final List<DescSlice> Function(String? catId) slicesFor;
  final List<ActualTransaction> Function(String? catId, String sliceId) rowsFor;

  // Net transfers
  final List<NetTransferRow> netRows;
  final List<String> transferHistoryLabels;
  final Map<String, List<double>> transferHistoryByAccount;
  final List<Account> transferAccounts;

  // Trends (non-projection)
  final List<String> trendMonthLabels;
  final List<CategoryTrend> topTrends;

  const ActivityTab({
    super.key,
    required this.monthLabel,
    required this.appMode,
    required this.isDark,
    required this.money,
    required this.money0,
    required this.spendSegments,
    required this.spendTotal,
    required this.spent,
    required this.detailCategoryOptions,
    required this.slicesFor,
    required this.rowsFor,
    required this.netRows,
    required this.trendMonthLabels,
    required this.topTrends,
    required this.transferAccounts,
    required this.transferHistoryByAccount,
    required this.transferHistoryLabels,
  });

  @override
  State<ActivityTab> createState() => _ActivityTabState();
}

class _ActivityTabState extends State<ActivityTab> {
  CategoryView _spendView = CategoryView.share;
  String? _spendHoveredId;
  String? _spendSelectedId;

  String? _detailLeftCatId;
  String? _detailRightCatId;
  String? _detailLeftHovered;
  String? _detailLeftSelected;
  String? _detailRightHovered;
  String? _detailRightSelected;
  String? _transferHistId;
  bool _detailDefaultsApplied = false;

  final Set<String> _hiddenTrendIds = {};

  @override
  void didUpdateWidget(covariant ActivityTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset detail picks when month / data set changes
    if (oldWidget.monthLabel != widget.monthLabel ||
        oldWidget.detailCategoryOptions != widget.detailCategoryOptions) {
      _detailDefaultsApplied = false;
      _detailLeftCatId = null;
      _detailRightCatId = null;
    }
  }

  void _applyDetailDefaultsIfNeeded() {
    final opts = widget.detailCategoryOptions;
    if (_detailDefaultsApplied) {
      if (opts.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _detailLeftCatId = null;
            _detailRightCatId = null;
            _detailDefaultsApplied = false;
          });
        });
      }
      return;
    }
    if (opts.isEmpty) return;

    final multi = opts.where((c) => c.distinctCount >= 2).toList();
    final pool = multi.isNotEmpty ? multi : opts;

    final bySpend = List<DetailCatOption>.from(pool)
      ..sort((a, b) => b.total.compareTo(a.total));
    final byTx = List<DetailCatOption>.from(pool)
      ..sort((a, b) => b.txCount.compareTo(a.txCount));

    final leftId = bySpend.first.id;
    var rightId = byTx.first.id;
    if (rightId == leftId && byTx.length > 1) {
      rightId = byTx[1].id;
    } else if (rightId == leftId && bySpend.length > 1) {
      rightId = bySpend[1].id;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _detailDefaultsApplied) return;
      setState(() {
        _detailLeftCatId = leftId;
        _detailRightCatId = rightId;
        _detailDefaultsApplied = true;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    _applyDetailDefaultsIfNeeded();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Actual Spending by Category ──────────────────────────────
        AnalyticsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    'Actual Spending by Category',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 16),
                  ViewToggle(
                    view: _spendView,
                    showRanked: true,
                    onChanged: (v) => setState(() => _spendView = v),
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
                widget.spendTotal > 0
                    ? 'Total · ${widget.money(widget.spendTotal)}'
                    : 'No expenses recorded this month',
                style: TextStyle(fontSize: 14, color: colors.textSecondary),
              ),
              const SizedBox(height: 20),
              if (widget.spendSegments.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No expenses this month',
                    style: TextStyle(fontSize: 14, color: colors.textSecondary),
                  ),
                )
              else ...[
                if (_spendView == CategoryView.share)
                  ProportionalBar(
                    segments: widget.spendSegments,
                    total: widget.spendTotal,
                    selectedId: _spendSelectedId,
                    hoveredId: _spendHoveredId,
                    money0: widget.money0,
                    onHover: (id) => setState(() => _spendHoveredId = id),
                    onTap: (id) {
                      setState(() {
                        _spendSelectedId = _spendSelectedId == id ? null : id;
                      });
                    },
                  )
                else if (_spendView == CategoryView.treemap)
                  SizedBox(
                    height: 220,
                    width: double.infinity,
                    child: CategoryTreemap(
                      items: [
                        for (final s in widget.spendSegments)
                          TreemapItem(
                            id: s.id,
                            label: s.name,
                            value: s.amount,
                            valueLabel: widget.spendTotal > 0
                                ? '${widget.money0(s.amount)}  (${(s.amount / widget.spendTotal * 100).round()}%)'
                                : widget.money0(s.amount),
                            color: s.color,
                          ),
                      ],
                      selectedId: _spendSelectedId,
                      hoveredId: _spendHoveredId,
                      onHover: (id) => setState(() => _spendHoveredId = id),
                      onTap: (id) {
                        setState(() {
                          _spendSelectedId = _spendSelectedId == id ? null : id;
                        });
                      },
                    ),
                  )
                else
                  SizedBox(
                    height: 260,
                    width: double.infinity,
                    child: RankedSpendBars(
                      segments: widget.spendSegments,
                      total: widget.spendTotal,
                      selectedId: _spendSelectedId,
                      hoveredId: _spendHoveredId,
                      money0: widget.money0,
                      isDark: widget.isDark,
                      onHover: (id) => setState(() => _spendHoveredId = id),
                      onTap: (id) {
                        setState(() {
                          _spendSelectedId = _spendSelectedId == id ? null : id;
                        });
                      },
                    ),
                  ),
                const SizedBox(height: 12),
                SegmentLegend(
                  segments: widget.spendSegments,
                  total: widget.spendTotal,
                  selectedId: _spendSelectedId,
                  money0: widget.money0,
                  onTap: (id) {
                    setState(() {
                      _spendSelectedId = _spendSelectedId == id ? null : id;
                    });
                  },
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 20),

        // ── Spending detail ──────────────────────────────────────────
        _SpendingDetailCard(
          monthLabel: widget.monthLabel,
          detailCategoryOptions: widget.detailCategoryOptions,
          spent: widget.spent,
          slicesFor: widget.slicesFor,
          rowsFor: widget.rowsFor,
          money: widget.money,
          money0: widget.money0,
          leftCatId: _detailLeftCatId,
          rightCatId: _detailRightCatId,
          leftHovered: _detailLeftHovered,
          leftSelected: _detailLeftSelected,
          rightHovered: _detailRightHovered,
          rightSelected: _detailRightSelected,
          onLeftCatChanged: (id) => setState(() {
            _detailLeftCatId = id;
            _detailLeftSelected = null;
            _detailLeftHovered = null;
          }),
          onRightCatChanged: (id) => setState(() {
            _detailRightCatId = id;
            _detailRightSelected = null;
            _detailRightHovered = null;
          }),
          onLeftHover: (id) => setState(() => _detailLeftHovered = id),
          onRightHover: (id) => setState(() => _detailRightHovered = id),
          onLeftTap: (id) => setState(() {
            _detailLeftSelected = _detailLeftSelected == id ? null : id;
          }),
          onRightTap: (id) => setState(() {
            _detailRightSelected = _detailRightSelected == id ? null : id;
          }),
        ),

        const SizedBox(height: 20),

        // ── Net transfers ────────────────────────────────────────────
        _NetTransfersCard(
          monthLabel: widget.monthLabel,
          netRows: widget.netRows,
          money: widget.money,
          money0: widget.money0,
        ),
        if (widget.transferAccounts.isNotEmpty) ...[
          const SizedBox(height: 20),
          AnalyticsCard(
            child: _TransferHistoryCard(
              labels: widget.transferHistoryLabels,
              byAccount: widget.transferHistoryByAccount,
              accounts: widget.transferAccounts,
              selectedId: _transferHistId ?? widget.transferAccounts.first.id,
              onSelect: (id) => setState(() => _transferHistId = id),
              money0: widget.money0,
            ),
          ),
        ],
        // ── Category trends (non-projection) ─────────────────────────
        if (widget.appMode != AppMode.projection) ...[
          const SizedBox(height: 20),
          _CategoryTrendsCard(
            appMode: widget.appMode,
            trendMonthLabels: widget.trendMonthLabels,
            money0: widget.money0,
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

// ── Private cards ────────────────────────────────────────────────────

class _SpendingDetailCard extends StatelessWidget {
  final String monthLabel;
  final List<DetailCatOption> detailCategoryOptions;
  final Map<String, double> spent;
  final List<DescSlice> Function(String? catId) slicesFor;
  final List<ActualTransaction> Function(String? catId, String sliceId) rowsFor;
  final String Function(double) money;
  final String Function(double) money0;
  final String? leftCatId;
  final String? rightCatId;
  final String? leftHovered;
  final String? leftSelected;
  final String? rightHovered;
  final String? rightSelected;
  final ValueChanged<String> onLeftCatChanged;
  final ValueChanged<String> onRightCatChanged;
  final ValueChanged<String?> onLeftHover;
  final ValueChanged<String?> onRightHover;
  final ValueChanged<String> onLeftTap;
  final ValueChanged<String> onRightTap;

  const _SpendingDetailCard({
    required this.monthLabel,
    required this.detailCategoryOptions,
    required this.spent,
    required this.slicesFor,
    required this.rowsFor,
    required this.money,
    required this.money0,
    required this.leftCatId,
    required this.rightCatId,
    required this.leftHovered,
    required this.leftSelected,
    required this.rightHovered,
    required this.rightSelected,
    required this.onLeftCatChanged,
    required this.onRightCatChanged,
    required this.onLeftHover,
    required this.onRightHover,
    required this.onLeftTap,
    required this.onRightTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final leftSlices = slicesFor(leftCatId);
    final rightSlices = slicesFor(rightCatId);
    final leftTotal = leftCatId != null ? (spent[leftCatId!] ?? 0) : 0.0;
    final rightTotal = rightCatId != null ? (spent[rightCatId!] ?? 0) : 0.0;

    Widget side({
      required String? catId,
      required double catTotal,
      required List<DescSlice> slices,
      required String? hovered,
      required String? selected,
      required ValueChanged<String> onCatChanged,
      required ValueChanged<String?> onHover,
      required ValueChanged<String> onTap,
    }) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: detailCategoryOptions.isEmpty
                      ? Text(
                          'No categories',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.textSecondary,
                          ),
                        )
                      : DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            isDense: true,
                            value:
                                catId != null &&
                                    detailCategoryOptions.any(
                                      (c) => c.id == catId,
                                    )
                                ? catId
                                : detailCategoryOptions.first.id,
                            items: [
                              for (final c in detailCategoryOptions)
                                DropdownMenuItem(
                                  value: c.id,
                                  child: Text(
                                    c.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) onCatChanged(v);
                            },
                          ),
                        ),
                ),
                const SizedBox(width: 8),
                Text(
                  money(catTotal),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (slices.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No spending in this category',
                  style: TextStyle(fontSize: 14, color: colors.textSecondary),
                ),
              )
            else ...[
              DescRankedBars(
                slices: slices,
                total: catTotal,
                selectedId: selected,
                hoveredId: hovered,
                money0: money0,
                onHover: onHover,
                onTap: onTap,
              ),
              if (selected != null) ...[
                const SizedBox(height: 10),
                ..._txLines(
                  colors: colors,
                  rows: rowsFor(catId, selected),
                  money: money,
                ),
              ],
            ],
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Spending detail',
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
            'Category breakdown',
            style: TextStyle(fontSize: 14, color: colors.textSecondary),
          ),
          const SizedBox(height: 12),
          if (detailCategoryOptions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'No expenses this month',
                style: TextStyle(fontSize: 14, color: colors.textSecondary),
              ),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                side(
                  catId: leftCatId,
                  catTotal: leftTotal,
                  slices: leftSlices,
                  hovered: leftHovered,
                  selected: leftSelected,
                  onCatChanged: onLeftCatChanged,
                  onHover: onLeftHover,
                  onTap: onLeftTap,
                ),
                const SizedBox(width: 24),
                side(
                  catId: rightCatId,
                  catTotal: rightTotal,
                  slices: rightSlices,
                  hovered: rightHovered,
                  selected: rightSelected,
                  onCatChanged: onRightCatChanged,
                  onHover: onRightHover,
                  onTap: onRightTap,
                ),
              ],
            ),
        ],
      ),
    );
  }

  List<Widget> _txLines({
    required AppColors colors,
    required List<ActualTransaction> rows,
    required String Function(double) money,
  }) {
    if (rows.isEmpty) {
      return [
        Text(
          'No transactions',
          style: TextStyle(fontSize: 12, color: colors.textSecondary),
        ),
      ];
    }
    return [
      for (final t in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                child: Text(
                  '${t.date.month.toString().padLeft(2, '0')}/${t.date.day.toString().padLeft(2, '0')}',
                  style: TextStyle(fontSize: 12, color: colors.textSecondary),
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        t.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (t.notes != null && t.notes!.trim().isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          t.notes!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Text(
                money(t.amount),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.dangerColor,
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

class _NetTransfersCard extends StatelessWidget {
  final String monthLabel;
  final List<NetTransferRow> netRows;
  final String Function(double) money;
  final String Function(double) money0;

  const _NetTransfersCard({
    required this.monthLabel,
    required this.netRows,
    required this.money,
    required this.money0,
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
                'Net transfers',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                monthLabel,
                style: TextStyle(fontSize: 14, color: colors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Money moved between accounts (not income or spending)',
            style: TextStyle(fontSize: 14, color: colors.textSecondary),
          ),
          const SizedBox(height: 20),
          if (netRows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'No transfers this month',
                style: TextStyle(fontSize: 14, color: colors.textSecondary),
              ),
            )
          else
            NetTransfersChart(rows: netRows, money: money, money0: money0),
        ],
      ),
    );
  }
}

enum _TrendView { line, stack, table }

class _CategoryTrendsCard extends StatefulWidget {
  final AppMode appMode;
  final List<String> trendMonthLabels;
  final List<CategoryTrend> topTrends;
  final Set<String> hiddenTrendIds;
  final bool isDark;
  final ValueChanged<String> onToggle;
  final String Function(double) money0;

  const _CategoryTrendsCard({
    required this.appMode,
    required this.trendMonthLabels,
    required this.topTrends,
    required this.hiddenTrendIds,
    required this.isDark,
    required this.onToggle,
    required this.money0,
  });

  @override
  State<_CategoryTrendsCard> createState() => _CategoryTrendsCardState();
}

class _CategoryTrendsCardState extends State<_CategoryTrendsCard> {
  _TrendView _view = _TrendView.line;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final visible = [
      for (final t in widget.topTrends)
        if (!widget.hiddenTrendIds.contains(t.id)) t,
    ];

    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Category Trends',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 16),
              _TrendViewToggle(
                view: _view,
                onChanged: (v) => setState(() => _view = v),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            widget.appMode == AppMode.projection
                ? 'Top categories by budget (6 months)'
                : 'Actual spending by category (6 months)',
            style: TextStyle(fontSize: 14, color: colors.textSecondary),
          ),
          const SizedBox(height: 20),
          if (widget.topTrends.isEmpty)
            Text(
              'Not enough data yet',
              style: TextStyle(color: colors.textSecondary),
            )
          else ...[
            if (_view == _TrendView.line)
              SizedBox(
                height: 220,
                child: CategoryTrendsChart(
                  monthLabels: widget.trendMonthLabels,
                  trends: visible,
                  isDark: widget.isDark,
                ),
              )
            else if (_view == _TrendView.stack)
              _CategoryStackChart(
                monthLabels: widget.trendMonthLabels,
                trends: visible,
                isDark: widget.isDark,
                money0: widget.money0,
              )
            else
              _CategoryTrendTable(
                monthLabels: widget.trendMonthLabels,
                trends: visible,
                money0: widget.money0,
              ),
            const SizedBox(height: 16),
            Text(
              'Tap a category to show or hide',
              style: TextStyle(fontSize: 11, color: colors.textSecondary),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                for (final t in widget.topTrends)
                  InkWell(
                    onTap: () => widget.onToggle(t.id),
                    borderRadius: BorderRadius.circular(6),
                    child: Opacity(
                      opacity: widget.hiddenTrendIds.contains(t.id) ? 0.35 : 1,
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
                              decoration: widget.hiddenTrendIds.contains(t.id)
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

class _TrendViewToggle extends StatelessWidget {
  final _TrendView view;
  final ValueChanged<_TrendView> onChanged;

  const _TrendViewToggle({required this.view, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    Widget chip(String label, _TrendView v) {
      final on = view == v;
      return GestureDetector(
        onTap: () => onChanged(v),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: on ? colors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: on ? Colors.white : colors.textSecondary,
            ),
          ),
        ),
      );
    }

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
          chip('Line', _TrendView.line),
          chip('Stack', _TrendView.stack),
          chip('Table', _TrendView.table),
        ],
      ),
    );
  }
}

class _CategoryStackChart extends StatelessWidget {
  final List<String> monthLabels;
  final List<CategoryTrend> trends;
  final bool isDark;
  final String Function(double) money0;

  const _CategoryStackChart({
    required this.monthLabels,
    required this.trends,
    required this.isDark,
    required this.money0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (trends.isEmpty || monthLabels.isEmpty) {
      return const SizedBox.shrink();
    }

    double maxTotal = 0;
    final totals = <double>[];
    for (var m = 0; m < monthLabels.length; m++) {
      var sum = 0.0;
      for (final t in trends) {
        if (m < t.monthly.length) sum += t.monthly[m];
      }
      totals.add(sum);
      if (sum > maxTotal) maxTotal = sum;
    }
    if (maxTotal <= 0) maxTotal = 1;

    return Column(
      children: [
        for (var m = 0; m < monthLabels.length; m++) ...[
          if (m > 0) const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  monthLabels[m],
                  style: TextStyle(fontSize: 12, color: colors.textSecondary),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Builder(
                  builder: (context) {
                    return Tooltip(
                      waitDuration: const Duration(milliseconds: 400),
                      padding: EdgeInsets.zero,
                      decoration: const BoxDecoration(
                        color: Colors.transparent,
                      ),
                      richMessage: WidgetSpan(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: ChartTooltipStyle.box(
                            fill: colors.surfaceElevated,
                            border: colors.border,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                monthLabels[m],
                                style: ChartTooltipStyle.text(
                                  colors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Table(
                                defaultColumnWidth:
                                    const IntrinsicColumnWidth(),
                                children: [
                                  for (final t in trends)
                                    if (m < t.monthly.length &&
                                        t.monthly[m] > 0.005)
                                      TableRow(
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              right: 16,
                                              top: 1,
                                              bottom: 1,
                                            ),
                                            child: Text(
                                              t.name,
                                              style: ChartTooltipStyle.text(
                                                t.color,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            money0(t.monthly[m]),
                                            textAlign: TextAlign.right,
                                            style: ChartTooltipStyle.text(
                                              t.color,
                                            ),
                                          ),
                                        ],
                                      ),
                                  TableRow(
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: 16,
                                          top: 1,
                                          bottom: 1,
                                        ),
                                        child: Text(
                                          'Total',
                                          style: ChartTooltipStyle.text(
                                            colors.textPrimary,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        money0(totals[m]),
                                        textAlign: TextAlign.right,
                                        style: ChartTooltipStyle.text(
                                          colors.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: SizedBox(
                          height: 22,
                          child: LayoutBuilder(
                            builder: (context, box) {
                              final track = box.maxWidth;
                              return Stack(
                                children: [
                                  ColoredBox(
                                    color: colors.border.withValues(
                                      alpha: 0.25,
                                    ),
                                    child: const SizedBox.expand(),
                                  ),
                                  Row(
                                    children: [
                                      for (final t in trends)
                                        if (m < t.monthly.length &&
                                            t.monthly[m] > 0.005)
                                          SizedBox(
                                            width:
                                                track *
                                                (t.monthly[m] / maxTotal),
                                            height: 22,
                                            child: ColoredBox(color: t.color),
                                          ),
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 52,
                child: Text(
                  money0(totals[m]),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _CategoryTrendTable extends StatelessWidget {
  final List<String> monthLabels;
  final List<CategoryTrend> trends;
  final String Function(double) money0;

  const _CategoryTrendTable({
    required this.monthLabels,
    required this.trends,
    required this.money0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    String dash0(double v) => v.abs() < 0.005 ? '—' : money0(v);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 36,
        dataRowMinHeight: 32,
        dataRowMaxHeight: 36,
        columnSpacing: 16,
        columns: [
          const DataColumn(label: Text('Month')),
          for (final t in trends)
            DataColumn(
              numeric: true,
              label: Text(t.name, style: TextStyle(color: t.color)),
            ),
          const DataColumn(numeric: true, label: Text('Total')),
        ],
        rows: [
          for (var m = 0; m < monthLabels.length; m++)
            DataRow(
              cells: [
                DataCell(Text(monthLabels[m])),
                for (final t in trends)
                  DataCell(
                    Text(
                      dash0(m < t.monthly.length ? t.monthly[m] : 0),
                      style: TextStyle(color: colors.textPrimary),
                    ),
                  ),
                DataCell(
                  Text(
                    dash0(
                      trends.fold<double>(
                        0,
                        (s, t) => s + (m < t.monthly.length ? t.monthly[m] : 0),
                      ),
                    ),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _TransferHistoryCard extends StatelessWidget {
  final List<String> labels;
  final Map<String, List<double>> byAccount;
  final List<Account> accounts;
  final String selectedId;
  final ValueChanged<String> onSelect;
  final String Function(double) money0;

  const _TransferHistoryCard({
    required this.labels,
    required this.byAccount,
    required this.accounts,
    required this.selectedId,
    required this.onSelect,
    required this.money0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final series = byAccount[selectedId] ?? const <double>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Net transfer history',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            DropdownButton<String>(
              value: accounts.any((a) => a.id == selectedId)
                  ? selectedId
                  : accounts.first.id,
              underline: const SizedBox.shrink(),
              onChanged: (id) {
                if (id != null) onSelect(id);
              },
              items: [
                for (final a in accounts)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
            ),
          ],
        ),
        Text(
          'Last 6 months · transfer only',
          style: TextStyle(fontSize: 14, color: colors.textSecondary),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Column(
                  children: [
                    Text(
                      labels[i],
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      () {
                        final v = i < series.length ? series[i] : 0.0;
                        if (v.abs() < 0.005) return '—';
                        final n = money0(v.abs());
                        return v > 0 ? '+$n' : '-$n';
                      }(),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: () {
                          final v = i < series.length ? series[i] : 0.0;
                          if (v.abs() < 0.005) return colors.textPrimary;
                          return v > 0
                              ? colors.successColor
                              : colors.dangerColor;
                        }(),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
