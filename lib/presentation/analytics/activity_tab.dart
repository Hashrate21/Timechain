import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/app_settings.dart';
import '../widgets/category_treemap.dart';
import 'analytics_shared.dart';
import '../session_view_state.dart';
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
  final List<String> historyMonthLabels;
  final List<CategoryBudgetHistory> categoryBudgetHistory;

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
    required this.historyMonthLabels,
    required this.categoryBudgetHistory,
    required this.transferAccounts,
    required this.transferHistoryByAccount,
    required this.transferHistoryLabels,
  });

  @override
  State<ActivityTab> createState() => _ActivityTabState();
}

class _ActivityTabState extends State<ActivityTab> {
  CategoryView _spendView =
      CategoryView.values[SessionViewState.activitySpendView];
  String? _spendHoveredId;
  String? _spendSelectedId = SessionViewState.activitySpendSelectedId;

  String? _detailLeftCatId;
  String? _detailRightCatId;
  String? _detailLeftHovered;
  String? _detailLeftSelected;
  String? _detailRightHovered;
  String? _detailRightSelected;
  String? _transferHistId = SessionViewState.transferHistId;
  bool _detailDefaultsApplied = false;

  final Set<String> _hiddenTrendIds = SessionViewState.activityHiddenTrendIds;

  /// Categories shown in Category budget history. Null until first build,
  /// then starts with the category that has the most spending.
  Set<String>? _historySelectedIds = SessionViewState.historySelectedIds == null
      ? null
      : {...SessionViewState.historySelectedIds!};

  @override
  void initState() {
    super.initState();
    // Restore Spending detail picks only for the same month they were made in.
    if (SessionViewState.detailDefaultsApplied &&
        SessionViewState.detailMonthLabel == widget.monthLabel) {
      _detailLeftCatId = SessionViewState.detailLeftCatId;
      _detailRightCatId = SessionViewState.detailRightCatId;
      _detailLeftSelected = SessionViewState.detailLeftSelected;
      _detailRightSelected = SessionViewState.detailRightSelected;
      _detailDefaultsApplied = true;
    }
  }

  /// The options list is rebuilt on every Analytics build, so compare its
  /// contents rather than identity. Otherwise any rebuild would look like a
  /// data change and reset the Spending detail picks.
  static bool _sameDetailOptions(
    List<DetailCatOption> a,
    List<DetailCatOption> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].name != b[i].name ||
          a[i].total != b[i].total ||
          a[i].distinctCount != b[i].distinctCount ||
          a[i].txCount != b[i].txCount) {
        return false;
      }
    }
    return true;
  }

  void _rememberDetail() {
    SessionViewState.detailDefaultsApplied = _detailDefaultsApplied;
    SessionViewState.detailMonthLabel = widget.monthLabel;
    SessionViewState.detailLeftCatId = _detailLeftCatId;
    SessionViewState.detailRightCatId = _detailRightCatId;
    SessionViewState.detailLeftSelected = _detailLeftSelected;
    SessionViewState.detailRightSelected = _detailRightSelected;
  }

  /// A restored detail category can disappear (for example its spending was
  /// deleted while another screen was open). Fall back to the first option,
  /// which is what the dropdown would display anyway.
  void _dropMissingDetailCategories() {
    final opts = widget.detailCategoryOptions;
    if (!_detailDefaultsApplied || opts.isEmpty) return;
    final ids = {for (final c in opts) c.id};
    if (_detailLeftCatId != null && !ids.contains(_detailLeftCatId)) {
      _detailLeftCatId = opts.first.id;
      _detailLeftSelected = null;
    }
    if (_detailRightCatId != null && !ids.contains(_detailRightCatId)) {
      _detailRightCatId = opts.first.id;
      _detailRightSelected = null;
    }
  }

  Set<String> _effectiveHistorySelection() {
    final available = {for (final h in widget.categoryBudgetHistory) h.id};
    final kept = {
      for (final id in _historySelectedIds ?? const <String>{})
        if (available.contains(id)) id,
    };
    if (kept.isNotEmpty) return kept;
    if (widget.categoryBudgetHistory.isEmpty) return <String>{};
    // Sorted by total spending, so the first is the largest
    // (or the first available when nothing was spent).
    return {widget.categoryBudgetHistory.first.id};
  }

  void _toggleHistoryCategory(String id) {
    setState(() {
      final current = _effectiveHistorySelection();
      if (current.contains(id)) {
        if (current.length <= 1) return; // keep at least one selected
        current.remove(id);
      } else {
        current.add(id);
      }
      _historySelectedIds = current;
      SessionViewState.historySelectedIds = {...current};
    });
  }

  @override
  void didUpdateWidget(covariant ActivityTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset detail picks when month / data set changes
    if (oldWidget.monthLabel != widget.monthLabel ||
        !_sameDetailOptions(
          oldWidget.detailCategoryOptions,
          widget.detailCategoryOptions,
        )) {
      _detailDefaultsApplied = false;
      _detailLeftCatId = null;
      _detailRightCatId = null;
      _rememberDetail();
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
            _rememberDetail();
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
        _rememberDetail();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    _dropMissingDetailCategories();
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
                    onChanged: (v) => setState(() {
                      _spendView = v;
                      SessionViewState.activitySpendView = v.index;
                    }),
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
                        SessionViewState.activitySpendSelectedId =
                            _spendSelectedId;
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
                          SessionViewState.activitySpendSelectedId =
                              _spendSelectedId;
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
                          SessionViewState.activitySpendSelectedId =
                              _spendSelectedId;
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
                      SessionViewState.activitySpendSelectedId =
                          _spendSelectedId;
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
            _rememberDetail();
          }),
          onRightCatChanged: (id) => setState(() {
            _detailRightCatId = id;
            _detailRightSelected = null;
            _detailRightHovered = null;
            _rememberDetail();
          }),
          onLeftHover: (id) => setState(() => _detailLeftHovered = id),
          onRightHover: (id) => setState(() => _detailRightHovered = id),
          onLeftTap: (id) => setState(() {
            _detailLeftSelected = _detailLeftSelected == id ? null : id;
            _rememberDetail();
          }),
          onRightTap: (id) => setState(() {
            _detailRightSelected = _detailRightSelected == id ? null : id;
            _rememberDetail();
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
              onSelect: (id) => setState(() {
                _transferHistId = id;
                SessionViewState.transferHistId = id;
              }),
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
          const SizedBox(height: 20),
          _CategoryBudgetHistoryCard(
            monthLabels: widget.historyMonthLabels,
            categories: widget.categoryBudgetHistory,
            selectedIds: _effectiveHistorySelection(),
            money0: widget.money0,
            onToggle: _toggleHistoryCategory,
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
  _TrendView _view = _TrendView.values[SessionViewState.activityTrendView];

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
                onChanged: (v) => setState(() {
                  _view = v;
                  SessionViewState.activityTrendView = v.index;
                }),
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

class _CategoryBudgetHistoryCard extends StatelessWidget {
  final List<String> monthLabels;
  final List<CategoryBudgetHistory> categories;
  final Set<String> selectedIds;
  final String Function(double) money0;
  final ValueChanged<String> onToggle;

  const _CategoryBudgetHistoryCard({
    required this.monthLabels,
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
                'Category budget history',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                'Last 6 months',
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
                        child: _CategoryBudgetHistoryBlock(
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

class _CategoryBudgetHistoryBlock extends StatelessWidget {
  final CategoryBudgetHistory category;
  final List<String> monthLabels;
  final String Function(double) money0;

  const _CategoryBudgetHistoryBlock({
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
              rowLabel('Over/under'),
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
