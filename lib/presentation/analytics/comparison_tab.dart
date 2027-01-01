import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'analytics_shared.dart';
import 'analytics_card_visibility.dart';

class ComparisonTab extends StatelessWidget {
  final bool isDark;
  final String Function(double) money0;

  final List<MonthCompare> monthly;
  final List<CombinedRow> combinedRows;

  const ComparisonTab({
    super.key,
    required this.isDark,
    required this.money0,
    required this.monthly,
    required this.combinedRows,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    const defaultOrder = [
      AnalyticsCardIds.comparisonMonth,
      AnalyticsCardIds.comparisonHistory,
    ];

    AnalyticsCardVisibility.ensureLoaded();
    return ListenableBuilder(
      listenable: AnalyticsCardVisibility.listenable,
      builder: (context, _) {
        final hiddenCards = AnalyticsCardVisibility.hidden.value;
        bool show(String id) => !hiddenCards.contains(id);
        final showMonth = show(AnalyticsCardIds.comparisonMonth);
        final showHistory = show(AnalyticsCardIds.comparisonHistory);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AnalyticsCardsButton(
              tabKey: AnalyticsTabKeys.comparison,
              allTabCardIds: defaultOrder,
              options: [
                AnalyticsCardOption(
                  AnalyticsCardIds.comparisonMonth,
                  'Projected vs Actual vs Budget',
                ),
                AnalyticsCardOption(
                  AnalyticsCardIds.comparisonHistory,
                  'Projected vs Actual',
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...layoutOrderedAnalyticsCards(
              AnalyticsTabKeys.comparison,
              defaultOrder,
              {
            // ── Projected vs Actual vs Targeted (this month) ─────────────
            if (showMonth)
              AnalyticsCardIds.comparisonMonth: AnalyticsCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Projected vs Actual vs Budget',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Budget = Set amount, else projection (if defaults on)',
                      style: TextStyle(
                        fontSize: 14,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Selected month by category',
                      style: TextStyle(
                        fontSize: 14,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            'Category',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 90,
                          child: Text(
                            'Projected',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 90,
                          child: Text(
                            'Actual',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 90,
                          child: Text(
                            'Budget',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (combinedRows.isEmpty)
                      Text(
                        'No data for this month yet',
                        style: TextStyle(color: colors.textSecondary),
                      )
                    else
                      ...combinedRows.map((r) {
                        final overBudget = r.budget > 0 && r.actual > r.budget;
                        final overPlan =
                            r.projected > 0 && r.actual > r.projected;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: r.color,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        r.name,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 90,
                                child: Text(
                                  r.projected > 0 ? money0(r.projected) : '—',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(fontSize: 14),
                                ),
                              ),
                              SizedBox(
                                width: 90,
                                child: Text(
                                  r.actual.abs() < 0.005
                                      ? '—'
                                      : money0(r.actual),
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: r.actual.abs() < 0.005
                                        ? colors.textSecondary
                                        : (overBudget || overPlan
                                              ? AppColors.danger
                                              : null),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 90,
                                child: Text(
                                  r.budget > 0 ? money0(r.budget) : '—',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(fontSize: 14),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    const SizedBox(height: 6),
                    Divider(height: 1, color: colors.border),
                    const SizedBox(height: 10),
                    Builder(
                      builder: (_) {
                        final totP = combinedRows.fold<double>(
                          0,
                          (s, r) => s + r.projected,
                        );
                        final totA = combinedRows.fold<double>(
                          0,
                          (s, r) => s + r.actual,
                        );
                        final totB = combinedRows.fold<double>(
                          0,
                          (s, r) => s + r.budget,
                        );
                        return Row(
                          children: [
                            const Expanded(
                              flex: 3,
                              child: Text(
                                'Total',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 90,
                              child: Text(
                                totP > 0 ? money0(totP) : '—',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 90,
                              child: Text(
                                totA.abs() < 0.005 ? '—' : money0(totA),
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 90,
                              child: Text(
                                totB > 0 ? money0(totB) : '—',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            // ── Projected vs Actual (6 months) ───────────────────────────
            if (showHistory)
              AnalyticsCardIds.comparisonHistory: AnalyticsCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Projected vs Actual',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      monthly.isEmpty
                          ? 'Expense totals by month'
                          : 'Expense totals by month · ${monthly.first.label} – ${monthly.last.label}',
                      style: TextStyle(
                        fontSize: 14,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 220,
                      child: ProjectedActualChart(
                        months: monthly,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        LegendDot(color: colors.primary, label: 'Projected'),
                        const SizedBox(width: 16),
                        const LegendDot(
                          color: Color(0xFFF59E0B),
                          label: 'Actual',
                        ),
                      ],
                    ),
                  ],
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
