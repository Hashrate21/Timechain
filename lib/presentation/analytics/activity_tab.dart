import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/app_settings.dart';
import '../widgets/category_treemap.dart';
import 'analytics_shared.dart';
import '../session_view_state.dart';
import '../../domain/entities/actual_transaction.dart';
import '../../domain/entities/projected_transaction.dart';
import '../../domain/entities/account.dart';
import '../../core/utils/chart_tooltip.dart';
import '../../core/utils/description_utils.dart';
import '../../core/utils/money_format.dart';
import '../../domain/entities/category.dart';
import 'analytics_card_visibility.dart';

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
  final String transferHistoryRange;
  final Map<String, List<double>> transferHistoryByAccount;
  final List<Account> transferAccounts;

  // Trends (non-projection)
  final List<String> trendMonthLabels;
  final List<CategoryTrend> topTrends;

  // Description history
  final List<ActualTransaction> transactions;
  final List<Category> categories;
  final AppSettings settings;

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
    required this.transferHistoryRange,
    required this.transactions,
    required this.categories,
    required this.settings,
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


  @override
  void initState() {
    super.initState();
    AnalyticsCardVisibility.ensureLoaded();
    // Restore automatic defaults only for the same month. Categories the
    // user picked themselves are kept across every month of this session.
    if (SessionViewState.detailDefaultsApplied &&
        SessionViewState.detailMonthLabel == widget.monthLabel) {
      _detailLeftCatId = SessionViewState.detailLeftCatId;
      _detailRightCatId = SessionViewState.detailRightCatId;
      _detailLeftSelected = SessionViewState.detailLeftSelected;
      _detailRightSelected = SessionViewState.detailRightSelected;
      _detailDefaultsApplied = true;
    }
    _forgetDeletedDetailPicks();
    if (SessionViewState.detailUserLeftCatId != null) {
      _detailLeftCatId = SessionViewState.detailUserLeftCatId;
    }
    if (SessionViewState.detailUserRightCatId != null) {
      _detailRightCatId = SessionViewState.detailUserRightCatId;
    }
  }

  Category? _detailCategory(String? id) {
    if (id == null) return null;
    for (final c in widget.categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// A picked category that was deleted goes back to the automatic default.
  void _forgetDeletedDetailPicks() {
    final left = SessionViewState.detailUserLeftCatId;
    if (left != null && _detailCategory(left) == null) {
      SessionViewState.detailUserLeftCatId = null;
      _detailLeftCatId = null;
      _detailLeftSelected = null;
      _detailLeftHovered = null;
      _detailDefaultsApplied = false;
    }
    final right = SessionViewState.detailUserRightCatId;
    if (right != null && _detailCategory(right) == null) {
      SessionViewState.detailUserRightCatId = null;
      _detailRightCatId = null;
      _detailRightSelected = null;
      _detailRightHovered = null;
      _detailDefaultsApplied = false;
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
    _forgetDeletedDetailPicks();
    final opts = widget.detailCategoryOptions;
    if (!_detailDefaultsApplied || opts.isEmpty) return;
    final ids = {for (final c in opts) c.id};
    if (_detailLeftCatId != null &&
        !ids.contains(_detailLeftCatId) &&
        _detailLeftCatId != SessionViewState.detailUserLeftCatId) {
      _detailLeftCatId = opts.first.id;
      _detailLeftSelected = null;
    }
    if (_detailRightCatId != null &&
        !ids.contains(_detailRightCatId) &&
        _detailRightCatId != SessionViewState.detailUserRightCatId) {
      _detailRightCatId = opts.first.id;
      _detailRightSelected = null;
    }
  }


  @override
  void didUpdateWidget(covariant ActivityTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reapply automatic defaults when month / data set changes, keeping
    // any category the user picked on either side.
    if (oldWidget.monthLabel != widget.monthLabel ||
        !_sameDetailOptions(
          oldWidget.detailCategoryOptions,
          widget.detailCategoryOptions,
        )) {
      _forgetDeletedDetailPicks();
      _detailDefaultsApplied = false;
      _detailLeftCatId = SessionViewState.detailUserLeftCatId;
      _detailRightCatId = SessionViewState.detailUserRightCatId;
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
            _detailLeftCatId = SessionViewState.detailUserLeftCatId;
            _detailRightCatId = SessionViewState.detailUserRightCatId;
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
        _detailLeftCatId = SessionViewState.detailUserLeftCatId ?? leftId;
        _detailRightCatId = SessionViewState.detailUserRightCatId ?? rightId;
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

    const defaultOrder = [
      AnalyticsCardIds.actualSpendingByCategory,
      AnalyticsCardIds.spendingDetail,
      AnalyticsCardIds.descriptionHistory,
      AnalyticsCardIds.categoryTrends,
      AnalyticsCardIds.netTransfers,
      AnalyticsCardIds.netTransferHistory,
    ];

    return ListenableBuilder(
      listenable: AnalyticsCardVisibility.listenable,
      builder: (context, _) {
        final hiddenCards = AnalyticsCardVisibility.hidden.value;
        bool show(String id) => !hiddenCards.contains(id);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AnalyticsCardsButton(
              tabKey: AnalyticsTabKeys.activity,
              allTabCardIds: defaultOrder,
              options: [
                AnalyticsCardOption(
                  AnalyticsCardIds.actualSpendingByCategory,
                  'Actual Spending by Category',
                ),
                AnalyticsCardOption(
                  AnalyticsCardIds.spendingDetail,
                  'Spending Detail',
                ),
                AnalyticsCardOption(
                  AnalyticsCardIds.descriptionHistory,
                  'Description History',
                ),
                AnalyticsCardOption(
                  AnalyticsCardIds.categoryTrends,
                  'Category Trends',
                ),
                AnalyticsCardOption(
                  AnalyticsCardIds.netTransfers,
                  'Net Transfers',
                ),
                AnalyticsCardOption(
                  AnalyticsCardIds.netTransferHistory,
                  'Net Transfer History',
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...layoutOrderedAnalyticsCards(
              AnalyticsTabKeys.activity,
              defaultOrder,
              {
              // ── Actual Spending by Category ──────────────────────────
              if (show(AnalyticsCardIds.actualSpendingByCategory))
                AnalyticsCardIds.actualSpendingByCategory: AnalyticsCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Actual Spending by Category',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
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
                            style: TextStyle(
                              fontSize: 14,
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.spendTotal > 0
                            ? 'Total · ${widget.money(widget.spendTotal)}'
                            : 'No expenses recorded this month',
                        style: TextStyle(
                          fontSize: 14,
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (widget.spendSegments.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Text(
                            'No expenses this month',
                            style: TextStyle(
                              fontSize: 14,
                              color: colors.textSecondary,
                            ),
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
                            onHover: (id) =>
                                setState(() => _spendHoveredId = id),
                            onTap: (id) {
                              setState(() {
                                _spendSelectedId = _spendSelectedId == id
                                    ? null
                                    : id;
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
                              onHover: (id) =>
                                  setState(() => _spendHoveredId = id),
                              onTap: (id) {
                                setState(() {
                                  _spendSelectedId = _spendSelectedId == id
                                      ? null
                                      : id;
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
                              onHover: (id) =>
                                  setState(() => _spendHoveredId = id),
                              onTap: (id) {
                                setState(() {
                                  _spendSelectedId = _spendSelectedId == id
                                      ? null
                                      : id;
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
                              _spendSelectedId = _spendSelectedId == id
                                  ? null
                                  : id;
                              SessionViewState.activitySpendSelectedId =
                                  _spendSelectedId;
                            });
                          },
                        ),
                      ],
                    ],
                  ),
                ),

              // ── Spending detail ──────────────────────────────────────
              if (show(AnalyticsCardIds.spendingDetail))
                AnalyticsCardIds.spendingDetail: _SpendingDetailCard(
                  monthLabel: widget.monthLabel,
                  categories: widget.categories,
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
                    SessionViewState.detailUserLeftCatId = id;
                    _detailLeftCatId = id;
                    _detailLeftSelected = null;
                    _detailLeftHovered = null;
                    _rememberDetail();
                  }),
                  onRightCatChanged: (id) => setState(() {
                    SessionViewState.detailUserRightCatId = id;
                    _detailRightCatId = id;
                    _detailRightSelected = null;
                    _detailRightHovered = null;
                    _rememberDetail();
                  }),
                  onLeftHover: (id) => setState(() => _detailLeftHovered = id),
                  onRightHover: (id) =>
                      setState(() => _detailRightHovered = id),
                  onLeftTap: (id) => setState(() {
                    _detailLeftSelected = _detailLeftSelected == id ? null : id;
                    _rememberDetail();
                  }),
                  onRightTap: (id) => setState(() {
                    _detailRightSelected = _detailRightSelected == id
                        ? null
                        : id;
                    _rememberDetail();
                  }),
                ),

              // ── Description history ──────────────────────────────────
              if (show(AnalyticsCardIds.descriptionHistory))
                AnalyticsCardIds.descriptionHistory: _DescriptionHistoryCard(
                  monthLabel: widget.monthLabel,
                  transactions: widget.transactions,
                  categories: widget.categories,
                  detailLeftCatId: _detailLeftCatId,
                  money0: widget.money0,
                  money: widget.money,
                  settings: widget.settings,
                ),

              // ── Category trends (non-projection) ─────────────────────
              if (widget.appMode != AppMode.projection &&
                  show(AnalyticsCardIds.categoryTrends))
                AnalyticsCardIds.categoryTrends: _CategoryTrendsCard(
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


              // ── Net transfers ────────────────────────────────────────
              if (show(AnalyticsCardIds.netTransfers))
                AnalyticsCardIds.netTransfers: _NetTransfersCard(
                  monthLabel: widget.monthLabel,
                  netRows: widget.netRows,
                  money: widget.money,
                  money0: widget.money0,
                ),
              if (widget.transferAccounts.isNotEmpty &&
                  show(AnalyticsCardIds.netTransferHistory))
                AnalyticsCardIds.netTransferHistory: AnalyticsCard(
                  child: _TransferHistoryCard(
                    labels: widget.transferHistoryLabels,
                    monthRange: widget.transferHistoryRange,
                    byAccount: widget.transferHistoryByAccount,
                    accounts: widget.transferAccounts,
                    selectedId:
                        _transferHistId ?? widget.transferAccounts.first.id,
                    onSelect: (id) => setState(() {
                      _transferHistId = id;
                      SessionViewState.transferHistId = id;
                    }),
                    money0: widget.money0,
                  ),
                ),
              },
            ),
          ],
        );
      },
    );
  }
}

// ── Private cards ────────────────────────────────────────────────────

class _SpendingDetailCard extends StatelessWidget {
  final String monthLabel;
  final List<Category> categories;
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
    required this.categories,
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
      // Keep a picked category in the list even if it has no spending
      // in the current month.
      final sideOptions = <(String, String)>[
        for (final c in detailCategoryOptions) (c.id, c.name),
      ];
      if (catId != null &&
          !detailCategoryOptions.any((c) => c.id == catId)) {
        for (final c in categories) {
          if (c.id == catId) {
            sideOptions.add((c.id, c.name));
            break;
          }
        }
      }

      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: sideOptions.isEmpty
                      ? Text(
                          'No categories',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.textSecondary,
                          ),
                        )
                      : Align(
                          alignment: Alignment.centerLeft,
                          child: _CategoryChipDropdown(
                            options: sideOptions,
                            selected:
                                catId != null &&
                                    sideOptions.any(
                                      (c) => c.$1 == catId,
                                    )
                                ? catId
                                : sideOptions.first.$1,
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
                'Spending Detail',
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
          if (detailCategoryOptions.isEmpty &&
              leftCatId == null &&
              rightCatId == null)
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
                'Net Transfers',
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
                width: monthLabels.any((l) => l.contains("'")) ? 48 : 28,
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
  final String monthRange;
  final Map<String, List<double>> byAccount;
  final List<Account> accounts;
  final String selectedId;
  final ValueChanged<String> onSelect;
  final String Function(double) money0;

  const _TransferHistoryCard({
    required this.labels,
    required this.monthRange,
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
              'Net Transfer History',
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
          '$monthRange · transfer only',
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

// ── Description history ──────────────────────────────────────────────

/// Sentinel category id meaning "All categories".
const _descHistoryAll = '__all__';

/// Rows shown before the "Show all" expander appears.
const _descHistoryRowCap = 15;

const _descHistoryLabelWidth = 180.0;
const _descHistoryTotalWidth = 96.0;

class _DescHistoryRow {
  final String label;
  final List<double> monthly;
  final double total;
  const _DescHistoryRow({
    required this.label,
    required this.monthly,
    required this.total,
  });
}

class _DescHistoryCategory {
  final String id;
  final String name;
  const _DescHistoryCategory(this.id, this.name);
}

/// One expense category's descriptions, month by month (actuals only).
class _DescriptionHistoryCard extends StatefulWidget {
  /// Analytics selected month, as 'yyyy-MM'.
  final String monthLabel;
  final List<ActualTransaction> transactions;
  final List<Category> categories;

  /// Spending detail's left category, used as the starting pick.
  final String? detailLeftCatId;
  final String Function(double) money0;
  final String Function(double) money;
  final AppSettings settings;

  const _DescriptionHistoryCard({
    required this.monthLabel,
    required this.transactions,
    required this.categories,
    required this.detailLeftCatId,
    required this.money0,
    required this.money,
    required this.settings,
  });

  @override
  State<_DescriptionHistoryCard> createState() =>
      _DescriptionHistoryCardState();
}

class _DescriptionHistoryCardState extends State<_DescriptionHistoryCard> {
  final ScrollController _tableScroll = ScrollController();

  @override
  void dispose() {
    _tableScroll.dispose();
    super.dispose();
  }

  bool _showAll = SessionViewState.descriptionHistoryShowAll;

  /// Short values for the 12-month view, like Net by month on the dashboard.
  String _compact(double v) {
    final abs = v.abs();
    double magnitude = abs;
    var suffix = '';
    var decimals = 0;
    if (abs >= 999950) {
      magnitude = abs / 1000000;
      suffix = 'M';
      decimals = 1;
    } else if (abs >= 999.5) {
      magnitude = abs / 1000;
      suffix = 'k';
      decimals = 1;
    }
    if (decimals == 1 && magnitude.toStringAsFixed(1).endsWith('.0')) {
      decimals = 0;
    }
    final s = widget.settings;
    final core =
        formatMoney(
          magnitude,
          symbol: s.currencySymbol,
          showSymbol: s.showCurrencySymbol,
          negativeFormat: s.negativeFormat,
          decimals: decimals,
        ) +
        suffix;
    if (v < 0) {
      return s.negativeFormat == NegativeFormat.parentheses
          ? '($core)'
          : '-$core';
    }
    return core;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    // Expense categories only, the same set Spending detail draws from
    // (savings, income and transfer categories are left out).
    final expenseCats = [
      for (final c in widget.categories)
        if (c.isExpense) c,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final options = [
      const _DescHistoryCategory(_descHistoryAll, 'All categories'),
      for (final c in expenseCats) _DescHistoryCategory(c.id, c.name),
    ];
    final optionIds = {for (final o in options) o.id};

    // Pick: the user's choice, else Spending detail's left category, else All.
    var selected = SessionViewState.descriptionHistoryCatId;
    if (selected == null) {
      final left = widget.detailLeftCatId;
      selected = left != null && optionIds.contains(left)
          ? left
          : _descHistoryAll;
    } else if (!optionIds.contains(selected)) {
      selected = _descHistoryAll;
    }
    final selectedName = options.firstWhere((o) => o.id == selected).name;

    // Months: the last N months ending at the analytics selected month,
    // the same anchoring as Category budget history.
    final parts = widget.monthLabel.split('-');
    final endYear = int.tryParse(parts.first) ?? DateTime.now().year;
    final endMonth = parts.length > 1
        ? (int.tryParse(parts[1]) ?? DateTime.now().month)
        : DateTime.now().month;
    final length =
        const [3, 6, 12].contains(SessionViewState.descriptionHistoryLength)
        ? SessionViewState.descriptionHistoryLength
        : 6;
    final months = [
      for (var i = length - 1; i >= 0; i--) DateTime(endYear, endMonth - i, 1),
    ];
    final monthLabels = analyticsAxisMonths(months);
    int? monthIndexOf(DateTime d) {
      for (var i = 0; i < months.length; i++) {
        if (months[i].year == d.year && months[i].month == d.month) return i;
      }
      return null;
    }

    final expenseCatIds = {for (final c in expenseCats) c.id};

    // Group by normalized description (case, punctuation and spacing ignored).
    final amounts = <String, List<double>>{};
    final spellings = <String, Map<String, int>>{};
    for (final t in widget.transactions) {
      if (t.type != TransactionType.expense) continue;
      if (!expenseCatIds.contains(t.categoryId)) continue;
      if (selected != _descHistoryAll && t.categoryId != selected) continue;
      final mi = monthIndexOf(t.date);
      if (mi == null) continue;
      final raw = t.name.trim();
      var key = normalizeDescriptionKey(raw);
      if (key.isEmpty) key = raw.toLowerCase();
      final list = amounts.putIfAbsent(
        key,
        () => List<double>.filled(length, 0),
      );
      list[mi] += t.amount;
      final label = raw.isEmpty ? '(No description)' : raw;
      final counts = spellings.putIfAbsent(key, () => <String, int>{});
      counts[label] = (counts[label] ?? 0) + 1;
    }

    final rows = <_DescHistoryRow>[];
    for (final e in amounts.entries) {
      final total = e.value.fold<double>(0, (s, v) => s + v);
      if (e.value.every((v) => v.abs() < 0.005)) continue;
      final counts = spellings[e.key] ?? const <String, int>{};
      final label = resolveCanonicalDescription(e.key, [
        for (final s in counts.entries) DescriptionCount(s.key, s.value),
      ]);
      rows.add(
        _DescHistoryRow(
          label: e.key.isEmpty
              ? '(No description)'
              : (label.isEmpty ? e.key : label),
          monthly: e.value,
          total: total,
        ),
      );
    }
    // Sorting: 'total', 'description', or a specific month key.
    String monthSortKey(DateTime d) => 'month:${d.year}-${d.month}';
    var sortKey = SessionViewState.descriptionHistorySort;
    var sortAscending = SessionViewState.descriptionHistorySortAscending;
    if (sortKey != 'total' &&
        sortKey != 'description' &&
        !months.any((d) => monthSortKey(d) == sortKey)) {
      sortKey = 'total';
      sortAscending = false;
      SessionViewState.descriptionHistorySort = sortKey;
      SessionViewState.descriptionHistorySortAscending = sortAscending;
    }
    final activeSort = sortKey;
    final activeAscending = sortAscending;
    final sortMonthIndex = months.indexWhere(
      (d) => monthSortKey(d) == activeSort,
    );

    double sortValue(double v) => v.abs() < 0.005 ? 0 : v;
    rows.sort((a, b) {
      var primary = 0;
      if (activeSort == 'description') {
        final c = a.label.toLowerCase().compareTo(b.label.toLowerCase());
        primary = activeAscending ? c : -c;
      } else {
        final av = sortValue(
          sortMonthIndex >= 0 ? a.monthly[sortMonthIndex] : a.total,
        );
        final bv = sortValue(
          sortMonthIndex >= 0 ? b.monthly[sortMonthIndex] : b.total,
        );
        primary = activeAscending ? av.compareTo(bv) : bv.compareTo(av);
      }
      if (primary != 0) return primary;
      final byTotal = sortValue(b.total).compareTo(sortValue(a.total));
      if (byTotal != 0) return byTotal;
      return a.label.toLowerCase().compareTo(b.label.toLowerCase());
    });

    void sortBy(String key) {
      setState(() {
        if (activeSort == key) {
          SessionViewState.descriptionHistorySortAscending = !activeAscending;
        } else {
          SessionViewState.descriptionHistorySortAscending =
              key == 'description';
        }
        SessionViewState.descriptionHistorySort = key;
      });
    }

    final compact = length > 6;
    final shown = _showAll ? rows : rows.take(_descHistoryRowCap).toList();

    Widget amountCell(
      double v, {
      required String monthText,
      required String rowLabel,
      bool bold = false,
    }) {
      final zero = v.abs() < 0.005;
      final text = zero ? '—' : (compact ? _compact(v) : widget.money0(v));
      final child = Text(
        text,
        textAlign: TextAlign.right,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 13,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: zero ? colors.textSecondary : colors.textPrimary,
        ),
      );
      if (zero || !compact) return child;
      return Tooltip(
        message: '$rowLabel · $monthText · ${widget.money(v)}',
        waitDuration: const Duration(milliseconds: 400),
        child: child,
      );
    }

    Widget table() {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      const radius = BorderRadius.all(Radius.circular(6));
      final hPad = compact ? 6.0 : 10.0;
      final cellPadding = EdgeInsets.symmetric(horizontal: hPad, vertical: 7);
      const tabular = [FontFeature.tabularFigures()];

      double contrast(Color a, Color b) {
        final la = a.computeLuminance();
        final lb = b.computeLuminance();
        return ((la > lb ? la : lb) + 0.05) / ((la > lb ? lb : la) + 0.05);
      }

      final headerFill = colors.primary;
      const darkHeaderText = Color(0xFF111827);
      final headerText =
          contrast(headerFill, Colors.white) >=
              contrast(headerFill, darkHeaderText)
          ? Colors.white
          : darkHeaderText;
      // Shade the Total header away from its text color to keep contrast.
      final headerTotalFill = Color.lerp(
        headerFill,
        headerText == Colors.white ? Colors.black : Colors.white,
        0.18,
      )!;
      final plainFill = colors.surface;
      final bandFill = Color.alphaBlend(
        colors.primary.withValues(alpha: isDark ? 0.07 : 0.08),
        colors.surface,
      );
      final grid = Color.alphaBlend(
        colors.textPrimary.withValues(alpha: isDark ? 0.12 : 0.13),
        colors.surface,
      );
      final gridSide = BorderSide(color: grid, width: 1);

      final headerStyle = TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: headerText,
      );

      Widget cell(Widget child, {Color? fill, bool numeric = true}) {
        return Container(
          color: fill,
          width: double.infinity,
          padding: cellPadding,
          alignment: numeric ? Alignment.centerRight : Alignment.centerLeft,
          child: child,
        );
      }

      Widget header(
        String text,
        String key, {
        bool numeric = true,
        bool total = false,
      }) {
        return _DescHistorySortHeader(
          key: ValueKey(key),
          label: text,
          numeric: numeric,
          sorted: activeSort == key,
          ascending: activeAscending,
          fill: total ? headerTotalFill : headerFill,
          textColor: headerText,
          padding: cellPadding,
          style: headerStyle,
          onTap: () => sortBy(key),
        );
      }

      String valueText(double v) =>
          v.abs() < 0.005 ? '—' : (compact ? _compact(v) : widget.money0(v));

      return LayoutBuilder(
        builder: (context, constraints) {
          // Keep the description readable; scroll sideways only when the
          // months and totals cannot fit in the card.
          final baseStyle = DefaultTextStyle.of(context).style;
          final scaler = MediaQuery.textScalerOf(context);
          final direction = Directionality.of(context);
          double measure(String text, TextStyle style) {
            final painter = TextPainter(
              text: TextSpan(text: text, style: baseStyle.merge(style)),
              textDirection: direction,
              textScaler: scaler,
              maxLines: 1,
            )..layout();
            final width = painter.width;
            painter.dispose();
            return width;
          }

          const valueStyle = TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            fontFeatures: tabular,
          );
          const totalStyle = TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            fontFeatures: tabular,
          );
          final measureCache = <String, double>{};
          double measured(String text, bool total) {
            final key = (total ? 't:' : 'v:') + text;
            return measureCache.putIfAbsent(
              key,
              () => measure(text, total ? totalStyle : valueStyle),
            );
          }

          var monthWidth = scaler.scale(compact ? 52.0 : 64.0);
          var totalWidth = scaler.scale(_descHistoryTotalWidth);
          for (var i = 0; i < monthLabels.length; i++) {
            final arrowWidth = i == sortMonthIndex ? 15.0 : 0.0;
            final w =
                measure(monthLabels[i], headerStyle) +
                hPad * 2 +
                2 +
                arrowWidth;
            if (w > monthWidth) monthWidth = w;
          }
          if (activeSort == 'total') {
            final w =
                measure('Total', headerStyle) + hPad * 2 + 2 + 15;
            if (w > totalWidth) totalWidth = w;
          }
          for (final r in rows) {
            for (final v in r.monthly) {
              final w = measured(valueText(v), false) + hPad * 2 + 2;
              if (w > monthWidth) monthWidth = w;
            }
            final w = measured(valueText(r.total), true) + hPad * 2 + 2;
            if (w > totalWidth) totalWidth = w;
          }

          // Footer sums every description, including rows hidden by the cap.
          final footerRow = _DescHistoryRow(
            label: 'Total',
            monthly: [
              for (var i = 0; i < length; i++)
                rows.fold<double>(0, (sum, r) => sum + r.monthly[i]),
            ],
            total: rows.fold<double>(0, (sum, r) => sum + r.total),
          );
          for (var i = 0; i < length; i++) {
            final w =
                measured(valueText(footerRow.monthly[i]), true) + hPad * 2 + 2;
            if (w > monthWidth) monthWidth = w;
          }
          final footerGrandWidth =
              measured(valueText(footerRow.total), true) + hPad * 2 + 2;
          if (footerGrandWidth > totalWidth) totalWidth = footerGrandWidth;

          final labelWidth = scaler.scale(_descHistoryLabelWidth + 20);
          final minWidth = labelWidth + monthWidth * length + totalWidth;
          final available = constraints.maxWidth;
          final overflow = available.isFinite && minWidth > available;
          final tableWidth = available.isFinite
              ? (overflow ? minWidth : available)
              : minWidth;

          TableRow bodyRow(_DescHistoryRow r, int index) {
            final fill = index.isEven ? plainFill : bandFill;
            final totalFill = Color.alphaBlend(
              colors.primary.withValues(alpha: isDark ? 0.16 : 0.14),
              colors.surface,
            ).withValues(alpha: 1);
            return TableRow(
              decoration: BoxDecoration(color: fill),
              children: [
                cell(
                  Tooltip(
                    message: r.label,
                    waitDuration: const Duration(milliseconds: 600),
                    child: SizedBox(
                      width: double.infinity,
                      child: Text(
                        r.label,
                        textAlign: TextAlign.left,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  numeric: false,
                ),
                for (var i = 0; i < length; i++)
                  cell(
                    amountCell(
                      r.monthly[i],
                      monthText: monthLabels[i],
                      rowLabel: r.label,
                    ),
                  ),
                cell(
                  amountCell(
                    r.total,
                    monthText: 'Total',
                    rowLabel: r.label,
                    bold: true,
                  ),
                  fill: totalFill,
                ),
              ],
            );
          }

          final footerFill = Color.alphaBlend(
            colors.primary.withValues(alpha: isDark ? 0.16 : 0.14),
            colors.surface,
          ).withValues(alpha: 1);
          final grandTotalFill = Color.alphaBlend(
            colors.primary.withValues(alpha: isDark ? 0.28 : 0.25),
            colors.surface,
          ).withValues(alpha: 1);
          final footerBorder = Color.alphaBlend(
            colors.textPrimary.withValues(alpha: isDark ? 0.35 : 0.32),
            colors.surface,
          );

          Widget footerCell(
            Widget child, {
            bool numeric = true,
            bool grand = false,
          }) {
            return Container(
              color: grand ? grandTotalFill : footerFill,
              width: double.infinity,
              padding: cellPadding,
              alignment: numeric
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              foregroundDecoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: footerBorder, width: 2),
                ),
              ),
              child: child,
            );
          }

          final footer = TableRow(
            decoration: BoxDecoration(color: footerFill),
            children: [
              footerCell(
                Text(
                  'Total',
                  textAlign: TextAlign.left,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                numeric: false,
              ),
              for (var i = 0; i < length; i++)
                footerCell(
                  amountCell(
                    footerRow.monthly[i],
                    monthText: monthLabels[i],
                    rowLabel: 'Total',
                    bold: true,
                  ),
                ),
              footerCell(
                amountCell(
                  footerRow.total,
                  monthText: 'Total',
                  rowLabel: 'Total',
                  bold: true,
                ),
                grand: true,
              ),
            ],
          );

          final content = SizedBox(
            width: tableWidth,
            child: ClipRRect(
              borderRadius: radius,
              child: Table(
                defaultVerticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
                columnWidths: <int, TableColumnWidth>{
                  0: FixedColumnWidth(labelWidth),
                  for (var i = 1; i <= length; i++)
                    i: const FlexColumnWidth(),
                  length + 1: FixedColumnWidth(totalWidth),
                },
                border: TableBorder(
                  top: gridSide,
                  right: gridSide,
                  bottom: gridSide,
                  left: gridSide,
                  horizontalInside: gridSide,
                  verticalInside: gridSide,
                  borderRadius: radius,
                ),
                children: [
                  TableRow(
                    decoration: BoxDecoration(color: headerFill),
                    children: [
                      header('Description', 'description', numeric: false),
                      for (var i = 0; i < monthLabels.length; i++)
                        header(monthLabels[i], monthSortKey(months[i])),
                      header('Total', 'total', total: true),
                    ],
                  ),
                  for (var i = 0; i < shown.length; i++) bodyRow(shown[i], i),
                  footer,
                ],
              ),
            ),
          );

          if (!overflow) return content;
          return Scrollbar(
            controller: _tableScroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _tableScroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: 12),
              child: content,
            ),
          );
        },
      );
    }

    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Description History',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 16),
              _DescHistoryLengthToggle(
                value: length,
                onChanged: (n) => setState(() {
                  SessionViewState.descriptionHistoryLength = n;
                  final key = SessionViewState.descriptionHistorySort;
                  final kept = months
                      .skip(months.length > n ? months.length - n : 0)
                      .any((d) => monthSortKey(d) == key);
                  if (key != 'total' && key != 'description' && !kept) {
                    SessionViewState.descriptionHistorySort = 'total';
                    SessionViewState.descriptionHistorySortAscending = false;
                  }
                }),
              ),
              const Spacer(),
              _CategoryChipDropdown(
                options: [
                  for (final o in options) (o.id, o.name),
                ],
                selected: selected,
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    SessionViewState.descriptionHistoryCatId = v;
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Spending by description, month by month · ${analyticsMonthRange(months)}',
            style: TextStyle(fontSize: 14, color: colors.textSecondary),
          ),
          const SizedBox(height: 16),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                selected == _descHistoryAll
                    ? 'No spending in any category for these months'
                    : 'No spending in $selectedName for these months',
                style: TextStyle(fontSize: 14, color: colors.textSecondary),
              ),
            )
          else ...[
            table(),
            if (rows.length > _descHistoryRowCap) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => setState(() {
                  _showAll = !_showAll;
                  SessionViewState.descriptionHistoryShowAll = _showAll;
                }),
                child: Text(
                  _showAll ? 'Show fewer' : 'Show all ${rows.length}',
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _DescHistoryLengthToggle extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;

  const _DescHistoryLengthToggle({
    required this.value,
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
          for (final n in const [3, 6, 12])
            Tooltip(
              message: 'Last $n months',
              waitDuration: const Duration(milliseconds: 400),
              child: GestureDetector(
                onTap: () => onChanged(n),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: value == n ? colors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '$n mo',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: value == n ? Colors.white : colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Chip-style category dropdown shared by Description history and both
/// sides of Spending detail. Each option is a (category id, name) pair.
class _CategoryChipDropdown extends StatefulWidget {
  final List<(String, String)> options;
  final String selected;
  final ValueChanged<String?> onChanged;

  const _CategoryChipDropdown({
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  @override
  State<_CategoryChipDropdown> createState() => _CategoryChipDropdownState();
}

class _CategoryChipDropdownState extends State<_CategoryChipDropdown> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final baseStyle =
        Theme.of(context).textTheme.titleMedium ?? const TextStyle();
    final menuStyle = baseStyle.copyWith(color: colors.textPrimary);
    // Matches the selected tab chip in AnalyticsTabBar.
    final buttonStyle = DefaultTextStyle.of(context).style.merge(
      const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: Colors.white,
      ),
    );
    final fill = !_hovered
        ? colors.primary
        : colors.primary.computeLuminance() < 0.02
            ? Color.lerp(colors.primary, Colors.white, 0.12)!
            : Color.lerp(colors.primary, Colors.black, 0.12)!;

    // The closed box fits the selected category, while the opened list
    // stays wide enough for the longest category name.
    var menuWidth = 160.0;
    for (final o in widget.options) {
      final painter = TextPainter(
        text: TextSpan(text: o.$2, style: menuStyle),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final w = painter.width + 64;
      painter.dispose();
      if (w > menuWidth) menuWidth = w;
    }
    if (menuWidth > 360) menuWidth = 360;

    return LayoutBuilder(
      builder: (context, constraints) {
        // Horizontal padding (32) plus the arrow and its gap (26).
        var maxTextWidth = 200.0;
        if (constraints.maxWidth.isFinite) {
          final available = constraints.maxWidth - 58;
          if (available < maxTextWidth) {
            maxTextWidth = available < 0 ? 0 : available;
          }
        }
        final minTextWidth = maxTextWidth < 48 ? maxTextWidth : 48.0;

        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            constraints: const BoxConstraints(minWidth: 96, maxWidth: 280),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(8),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isDense: true,
                value: widget.selected,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 5,
                ),
                style: menuStyle,
                icon: const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(Icons.arrow_drop_down),
                ),
                iconSize: 20,
                iconEnabledColor: Colors.white,
                mouseCursor: SystemMouseCursors.click,
                dropdownColor: colors.surface,
                borderRadius: BorderRadius.circular(8),
                menuWidth: menuWidth,
                items: [
                  for (final o in widget.options)
                    DropdownMenuItem(
                      value: o.$1,
                      child: Text(o.$2, overflow: TextOverflow.ellipsis),
                    ),
                ],
                selectedItemBuilder: (context) => [
                  for (final o in widget.options)
                    if (o.$1 == widget.selected)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: minTextWidth,
                          maxWidth: maxTextWidth,
                        ),
                        child: Text(
                          o.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: buttonStyle,
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                ],
                onChanged: widget.onChanged,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DescHistorySortHeader extends StatefulWidget {
  final String label;
  final bool numeric;
  final bool sorted;
  final bool ascending;
  final Color fill;
  final Color textColor;
  final EdgeInsets padding;
  final TextStyle style;
  final VoidCallback onTap;

  const _DescHistorySortHeader({
    super.key,
    required this.label,
    required this.numeric,
    required this.sorted,
    required this.ascending,
    required this.fill,
    required this.textColor,
    required this.padding,
    required this.style,
    required this.onTap,
  });

  @override
  State<_DescHistorySortHeader> createState() => _DescHistorySortHeaderState();
}

class _DescHistorySortHeaderState extends State<_DescHistorySortHeader> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final label = Flexible(
      child: Text(
        widget.label,
        textAlign: widget.numeric ? TextAlign.right : TextAlign.left,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: widget.style,
      ),
    );
    final arrow = Icon(
      widget.ascending ? Icons.arrow_upward : Icons.arrow_downward,
      size: 12,
      color: widget.textColor,
    );

    return Semantics(
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            color: _hovered
                ? Color.lerp(widget.fill, widget.textColor, 0.12)!
                    .withValues(alpha: 1)
                : widget.fill,
            width: double.infinity,
            padding: widget.padding,
            alignment: widget.numeric
                ? Alignment.centerRight
                : Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: widget.numeric
                  ? MainAxisAlignment.end
                  : MainAxisAlignment.start,
              children: [
                if (widget.sorted && widget.numeric) ...[
                  arrow,
                  const SizedBox(width: 3),
                ],
                label,
                if (widget.sorted && !widget.numeric) ...[
                  const SizedBox(width: 3),
                  arrow,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
