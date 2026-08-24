import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/budget_target.dart';
import '../../core/utils/category_color.dart';
import '../../core/utils/money_format.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/category.dart';
import '../../domain/entities/projected_transaction.dart';
import '../providers/app_providers.dart';

class DashboardProjectionSidePanel extends ConsumerWidget {
  const DashboardProjectionSidePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final categoriesAsync = ref.watch(categoriesProvider);
    final transactionsAsync = ref.watch(actualTransactionsProvider);
    final templatesAsync = ref.watch(projectedTransactionsProvider);
    final service = ref.watch(projectionServiceProvider);
    final settingsAsync = ref.watch(settingsProvider);
    final paidIdsAsync = ref.watch(paidOccurrenceIdsProvider);
    final skippedIds =
        ref.watch(skippedOccurrenceIdsProvider).valueOrNull ?? <String>{};
    final budgetsAsync = ref.watch(currentMonthCategoryBudgetsProvider);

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

                      final now = DateTime.now();
                      final monthStart = DateTime(now.year, now.month, 1);
                      final monthEnd = DateTime(now.year, now.month + 1, 0);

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
                            t.date.year == now.year &&
                            t.date.month == now.month) {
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
                          .where((c) => !c.isIncome && !c.isTransfer)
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

                      var totalSpent = 0.0;
                      var totalBudget = 0.0;
                      final rows = <_PerfRow>[];

                      for (final cat in expenseCats) {
                        final spent = fillOf(cat);
                        final eff = effOf(cat);
                        if (!eff.hasTarget) continue;
                        final budget = eff.amount;
                        totalSpent += spent;
                        totalBudget += budget;
                        final ratio = budget <= 0 ? 0.0 : spent / budget;
                        final catColor = CategoryColor.parse(
                          cat.color,
                          fallback: colors.primary,
                        );
                        rows.add(
                          _PerfRow(
                            name: cat.name,
                            spent: spent,
                            budget: budget,
                            ratio: ratio,
                            catColor: catColor,
                          ),
                        );
                      }

                      rows.sort((a, b) {
                        final byRatio = b.ratio.compareTo(a.ratio);
                        if (byRatio != 0) return byRatio;
                        return b.budget.compareTo(a.budget);
                      });
                      final top5 = rows.take(5).toList();

                      final pct = totalBudget > 0
                          ? (totalSpent / totalBudget).clamp(0.0, 2.0)
                          : 0.0;
                      final remaining = totalBudget - totalSpent;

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
                                'Budget performance',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.15,
                                  color: colors.siderail,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'This month',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: colors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 13),
                              if (totalBudget <= 0)
                                Text(
                                  'No budgets set',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: colors.textSecondary,
                                  ),
                                )
                              else ...[
                                Text(
                                  money(totalSpent),
                                  style: TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.5,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'of ${money(totalBudget)} budgeted',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: colors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: SizedBox(
                                    height: 11,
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
                                              (totalSpent / totalBudget).clamp(
                                                0.0,
                                                1.0,
                                              ),
                                          child: ColoredBox(
                                            color: totalSpent > totalBudget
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
                                    fontWeight: FontWeight.w600,
                                    color: remaining >= 0
                                        ? colors.textSecondary
                                        : colors.dangerColor,
                                  ),
                                ),
                              ],
                              if (top5.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                Divider(height: 1, color: colors.border),
                                const SizedBox(height: 14),
                                Text(
                                  'Top categories',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.15,
                                    color: colors.siderail,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                for (final row in top5) ...[
                                  Text(
                                    row.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${money(row.spent)} / ${money(row.budget)}',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: SizedBox(
                                      height: 8,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          ColoredBox(
                                            color: colors.border.withValues(
                                              alpha: 0.5,
                                            ),
                                          ),
                                          FractionallySizedBox(
                                            alignment: Alignment.centerLeft,
                                            widthFactor: row.ratio.clamp(
                                              0.0,
                                              1.0,
                                            ),
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                color: row.ratio > 1
                                                    ? null
                                                    : (row.catColor.isGradient
                                                          ? null
                                                          : row.catColor.start),
                                                gradient: row.ratio > 1
                                                    ? const LinearGradient(
                                                        colors: [
                                                          Color(0xFFEF4444),
                                                          Color(0xFFF87171),
                                                        ],
                                                      )
                                                    : (row.catColor.isGradient
                                                          ? LinearGradient(
                                                              colors: [
                                                                row
                                                                    .catColor
                                                                    .start,
                                                                row
                                                                    .catColor
                                                                    .end!,
                                                              ],
                                                            )
                                                          : null),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    row.ratio > 1
                                        ? '${(row.ratio * 100).toStringAsFixed(0)}%  over'
                                        : '${(row.ratio * 100).toStringAsFixed(0)}%',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: row.ratio > 1
                                          ? colors.dangerColor
                                          : colors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                ],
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
}

class _PerfRow {
  final String name;
  final double spent;
  final double budget;
  final double ratio;
  final CategoryColor catColor;

  _PerfRow({
    required this.name,
    required this.spent,
    required this.budget,
    required this.ratio,
    required this.catColor,
  });
}
