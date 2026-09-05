import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/budget_target.dart';
import '../../core/utils/money_format.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/category.dart';
import '../../domain/entities/projected_transaction.dart';
import '../providers/app_providers.dart';

class CategoriesSidePanel extends ConsumerWidget {
  const CategoriesSidePanel({super.key});

  static const _monthNames = [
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final month = ref.watch(analyticsMonthProvider);
    final ym = '${month.year}-${month.month.toString().padLeft(2, '0')}';
    final monthLabel = '${_monthNames[month.month - 1]} ${month.year}';
    final categoriesAsync = ref.watch(categoriesProvider);
    final transactionsAsync = ref.watch(actualTransactionsProvider);
    final templatesAsync = ref.watch(projectedTransactionsProvider);
    final service = ref.watch(projectionServiceProvider);
    final settingsAsync = ref.watch(settingsProvider);
    final paidIdsAsync = ref.watch(paidOccurrenceIdsProvider);
    final skippedIds =
        ref.watch(skippedOccurrenceIdsProvider).valueOrNull ?? <String>{};
    final budgetsAsync = ref.watch(categoryBudgetsProvider(ym));

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 28, 24, 16),
      child: categoriesAsync.when(
        data: (categories) {
          return budgetsAsync.when(
            data: (budgets) {
              return transactionsAsync.when(
                data: (transactions) {
                  return templatesAsync.when(
                    data: (templates) {
                      final settings =
                          settingsAsync.valueOrNull ?? const AppSettings();
                      String money(double v) =>
                          formatMoneyFromSettings(v, settings);

                      final monthStart = DateTime(month.year, month.month, 1);
                      final monthEnd = DateTime(month.year, month.month + 1, 0);

                      final occurrences = service.expand(
                        templates: templates,
                        start: monthStart,
                        end: monthEnd,
                      );

                      final appMode = settings.appMode;
                      final useProjectionDefault =
                          appMode != AppMode.actuals &&
                          settings.useProjectionAsDefaultTarget;
                      final usePaidFill = appMode == AppMode.projection;

                      final spentByCategory = <String, double>{};
                      for (final t in transactions) {
                        if (t.type == TransactionType.expense &&
                            t.date.year == month.year &&
                            t.date.month == month.month) {
                          spentByCategory[t.categoryId] =
                              (spentByCategory[t.categoryId] ?? 0) + t.amount;
                        }
                      }

                      final projectedByCategory = <String, double>{};
                      for (final o in occurrences) {
                        if (o.type != TransactionType.expense) continue;
                        if (skippedIds.contains(o.id)) continue;
                        projectedByCategory[o.categoryId] =
                            (projectedByCategory[o.categoryId] ?? 0) + o.amount;
                      }

                      final paidIds = paidIdsAsync.valueOrNull ?? <String>{};
                      final paidProjectedByCategory = <String, double>{};
                      for (final o in occurrences) {
                        if (o.type != TransactionType.expense) continue;
                        if (skippedIds.contains(o.id)) continue;
                        if (!paidIds.contains(o.id)) continue;
                        paidProjectedByCategory[o.categoryId] =
                            (paidProjectedByCategory[o.categoryId] ?? 0) +
                            o.amount;
                      }

                      final expenseCats = categories
                          .where(
                            (c) => !c.isIncome && !c.isTransfer && !c.isSavings,
                          )
                          .toList();
                      final savingsCats = categories
                          .where((c) => c.isSavings)
                          .toList();

                      double fillOf(Category c) => usePaidFill
                          ? (paidProjectedByCategory[c.id] ?? 0.0)
                          : (spentByCategory[c.id] ?? 0.0);

                      EffectiveTarget effOf(Category c) => effectiveTarget(
                        categoryId: c.id,
                        useProjectionAsDefault: useProjectionDefault,
                        manualBudgets: budgets,
                        projectedByCategory: projectedByCategory,
                      );

                      var budgetedSpent = 0.0;
                      var allSpend = 0.0;
                      var totalBudget = 0.0;
                      final over = <_CatLine>[];
                      final unbudgeted = <_CatLine>[];
                      final noSpend = <_CatLine>[];

                      for (final cat in expenseCats) {
                        final spent = fillOf(cat);
                        final eff = effOf(cat);
                        final budget = eff.hasTarget ? eff.amount : 0.0;

                        allSpend += spent;
                        if (eff.hasTarget) {
                          budgetedSpent += spent;
                          totalBudget += budget;
                        }
                        if (eff.hasTarget && spent > budget) {
                          over.add(
                            _CatLine(
                              name: cat.name,
                              spent: spent,
                              budget: budget,
                              amount: spent - budget,
                            ),
                          );
                        }
                        if (spent > 0 && !eff.hasTarget) {
                          unbudgeted.add(
                            _CatLine(
                              name: cat.name,
                              spent: spent,
                              budget: 0,
                              amount: spent,
                            ),
                          );
                        }
                        if (eff.hasTarget && spent == 0) {
                          noSpend.add(
                            _CatLine(
                              name: cat.name,
                              spent: 0,
                              budget: budget,
                              amount: budget,
                            ),
                          );
                        }
                      }

                      var savedFill = 0.0;
                      var savedTarget = 0.0;
                      for (final cat in savingsCats) {
                        savedFill += fillOf(cat);
                        final eff = effOf(cat);
                        if (eff.hasTarget) savedTarget += eff.amount;
                      }

                      over.sort((a, b) => b.amount.compareTo(a.amount));
                      unbudgeted.sort((a, b) => b.amount.compareTo(a.amount));
                      noSpend.sort((a, b) => b.budget.compareTo(a.budget));

                      final pct = totalBudget > 0
                          ? (budgetedSpent / totalBudget).clamp(0.0, 2.0)
                          : 0.0;
                      final remaining = totalBudget - budgetedSpent;
                      final unbudgetedSum = allSpend - budgetedSpent;
                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colors.border),
                        ),
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                monthLabel,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.15,
                                  color: colors.siderail,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                money(budgetedSpent),
                                style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                  color: colors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                totalBudget > 0
                                    ? 'of ${money(totalBudget)} budgeted'
                                    : 'no budgets set',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: colors.textSecondary,
                                ),
                              ),
                              if (totalBudget > 0) ...[
                                const SizedBox(height: 12),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: SizedBox(
                                    height: 10,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        ColoredBox(
                                          color: colors.border.withValues(
                                            alpha: 0.35,
                                          ),
                                        ),
                                        FractionallySizedBox(
                                          alignment: Alignment.centerLeft,
                                          widthFactor:
                                              (budgetedSpent / totalBudget)
                                                  .clamp(0.0, 1.0),
                                          child: ColoredBox(
                                            color: budgetedSpent > totalBudget
                                                ? colors.dangerColor
                                                : colors.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  remaining >= 0
                                      ? '${(pct * 100).toStringAsFixed(0)}% · ${money(remaining)} left'
                                      : '${(pct * 100).toStringAsFixed(0)}% · ${money(-remaining)} over',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: remaining >= 0
                                        ? colors.yellow
                                        : colors.dangerColor,
                                  ),
                                ),
                              ],
                              if (unbudgetedSum > 0) ...[
                                const SizedBox(height: 14),
                                Text(
                                  money(allSpend),
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'all spend · ${money(unbudgetedSum)} unbudgeted',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ],
                              if (savingsCats.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                Divider(height: 1, color: colors.border),
                                const SizedBox(height: 14),
                                Text(
                                  'Saved in $monthLabel',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.15,
                                    color: colors.siderail,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  money(savedFill),
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                    color: savedFill > 0
                                        ? colors.successColor
                                        : colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  savedTarget > 0
                                      ? 'of ${money(savedTarget)} planned'
                                      : 'no savings target set',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ],
                              if (over.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                Divider(height: 1, color: colors.border),
                                const SizedBox(height: 14),
                                Text(
                                  'Over budget',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.15,
                                    color: colors.siderail,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                for (final row in over.take(3))
                                  _overRow(colors, money, row),
                              ],
                              if (unbudgeted.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                Divider(height: 1, color: colors.border),
                                const SizedBox(height: 14),
                                Text(
                                  'Unbudgeted spend',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.15,
                                    color: colors.siderail,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                for (final row in unbudgeted.take(5))
                                  _simpleRow(
                                    colors,
                                    row.name,
                                    money(row.amount),
                                    colors.dangerColor,
                                  ),
                              ],
                              if (noSpend.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                Divider(height: 1, color: colors.border),
                                const SizedBox(height: 14),
                                Text(
                                  'Budget, no spend',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.15,
                                    color: colors.siderail,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                for (final row in noSpend.take(3))
                                  _simpleRow(
                                    colors,
                                    row.name,
                                    money(row.budget),
                                    colors.textSecondary,
                                  ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Center(child: Text('$e')),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('$e')),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
      ),
    );
  }

  Widget _overRow(
    AppColors colors,
    String Function(double) money,
    _CatLine row,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  row.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '+${money(row.amount)}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: colors.dangerColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${money(row.spent)} / ${money(row.budget)}',
            style: TextStyle(fontSize: 12, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _simpleRow(
    AppColors colors,
    String name,
    String value,
    Color valueColor,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _CatLine {
  final String name;
  final double spent;
  final double budget;
  final double amount;

  _CatLine({
    required this.name,
    required this.spent,
    required this.budget,
    required this.amount,
  });
}
