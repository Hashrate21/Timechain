import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/budget_target.dart';
import '../../core/utils/money_format.dart';
import '../../core/utils/snackbars.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/category.dart';
import '../../domain/entities/projected_transaction.dart';
import '../providers/app_providers.dart';
import '../widgets/add_category_dialog.dart';
import '../session_view_state.dart';
import '../../core/utils/category_color.dart';

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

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
    final categoriesAsync = ref.watch(categoriesProvider);
    final transactionsAsync = ref.watch(actualTransactionsProvider);
    final templatesAsync = ref.watch(projectedTransactionsProvider);
    final service = ref.watch(projectionServiceProvider);
    final settingsAsync = ref.watch(settingsProvider);
    final paidIdsAsync = ref.watch(paidOccurrenceIdsProvider);
    final skippedIds =
        ref.watch(skippedOccurrenceIdsProvider).valueOrNull ?? <String>{};
    final budgetsAsync = ref.watch(categoryBudgetsProvider(ym));
    final lastAllowed = DateTime(DateTime.now().year, DateTime.now().month + 1);
    final canForward = DateTime(month.year, month.month).isBefore(lastAllowed);
    final monthLabel = '${_monthNames[month.month - 1]} ${month.year}';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 8, 32, 16),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                onPressed: () {
                  final m = ref.read(analyticsMonthProvider);
                  ref.read(analyticsMonthProvider.notifier).state = DateTime(
                    m.year,
                    m.month - 1,
                  );
                },
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Text(
                monthLabel,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: canForward
                    ? () {
                        final m = ref.read(analyticsMonthProvider);
                        ref.read(analyticsMonthProvider.notifier).state =
                            DateTime(m.year, m.month + 1);
                      }
                    : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
              PopupMenuButton<String>(
                tooltip: 'Reset Category budgets',
                onSelected: (v) async {
                  final repo = ref.read(categoryBudgetRepositoryProvider);
                  if (v == 'clear') {
                    await repo.clearMonth(ym);
                  } else if (v == 'recopy') {
                    await repo.recopyMonth(ym);
                  }
                  ref.invalidate(categoryBudgetsProvider(ym));
                  ref.invalidate(currentMonthCategoryBudgetsProvider);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'clear',
                    child: Text('Clear Sets (use projection)'),
                  ),
                  PopupMenuItem(
                    value: 'recopy',
                    child: Text('Re-copy previous month'),
                  ),
                ],
              ),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (context) =>
                        AddCategoryDialog(initialMonth: month),
                  );
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Category'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: categoriesAsync.when(
            data: (categories) {
              return budgetsAsync.when(
                data: (budgets) {
                  return transactionsAsync.when(
                    data: (transactions) {
                      return templatesAsync.when(
                        data: (templates) {
                          final monthStart = DateTime(
                            month.year,
                            month.month,
                            1,
                          );
                          final monthEnd = DateTime(
                            month.year,
                            month.month + 1,
                            0,
                          );

                          final occurrences = service.expand(
                            templates: templates,
                            start: monthStart,
                            end: monthEnd,
                          );
                          final settings =
                              settingsAsync.valueOrNull ?? const AppSettings();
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
                                  (spentByCategory[t.categoryId] ?? 0) +
                                  t.amount;
                            }
                          }

                          final projectedByCategory = <String, double>{};
                          for (final o in occurrences) {
                            if (o.type != TransactionType.expense) continue;
                            if (skippedIds.contains(o.id)) continue;
                            projectedByCategory[o.categoryId] =
                                (projectedByCategory[o.categoryId] ?? 0) +
                                o.amount;
                          }

                          final paidIds =
                              paidIdsAsync.valueOrNull ?? <String>{};
                          final paidProjectedByCategory = <String, double>{};
                          for (final o in occurrences) {
                            if (o.type != TransactionType.expense) continue;
                            if (skippedIds.contains(o.id)) continue;
                            if (!paidIds.contains(o.id)) continue;
                            paidProjectedByCategory[o.categoryId] =
                                (paidProjectedByCategory[o.categoryId] ?? 0) +
                                o.amount;
                          }

                          // Items that make up each card's amount, for the
                          // expandable detail list. Mirrors the fill rules:
                          // Projection mode counts paid projection occurrences,
                          // Actuals and Combined count actual transactions.
                          final detailsByCategory =
                              <String, List<_CategoryDetailItem>>{};
                          void addDetail(
                            String categoryId,
                            _CategoryDetailItem item,
                          ) {
                            detailsByCategory
                                .putIfAbsent(categoryId, () => [])
                                .add(item);
                          }

                          if (usePaidFill) {
                            for (final o in occurrences) {
                              if (skippedIds.contains(o.id)) continue;
                              if (!paidIds.contains(o.id)) continue;
                              addDetail(
                                o.categoryId,
                                _CategoryDetailItem(
                                  date: o.date,
                                  description: o.name,
                                  amount: o.amount,
                                  type: o.type,
                                ),
                              );
                            }
                          } else {
                            final seenTransferPairs = <String>{};
                            for (final t in transactions) {
                              if (t.date.year != month.year ||
                                  t.date.month != month.month) {
                                continue;
                              }
                              if (t.type == TransactionType.transfer) {
                                final pair = t.transferPairId;
                                if (pair != null &&
                                    !seenTransferPairs.add(pair)) {
                                  continue;
                                }
                              }
                              addDetail(
                                t.categoryId,
                                _CategoryDetailItem(
                                  date: t.date,
                                  description: t.name,
                                  amount: t.type == TransactionType.transfer
                                      ? t.amount.abs()
                                      : t.amount,
                                  type: t.type,
                                ),
                              );
                            }
                          }
                          for (final list in detailsByCategory.values) {
                            list.sort((a, b) {
                              final byDate = a.date.compareTo(b.date);
                              if (byDate != 0) return byDate;
                              return a.description.compareTo(b.description);
                            });
                          }

                          final emptyDetailText = usePaidFill
                              ? 'No items marked Paid in $monthLabel'
                              : 'No actual transactions in $monthLabel';

                          if (categories.isEmpty) {
                            return Center(
                              child: Text(
                                'No categories yet',
                                style: TextStyle(color: colors.textSecondary),
                              ),
                            );
                          }

                          final incomeCats = categories
                              .where((c) => c.isIncome && !c.isTransfer)
                              .toList();
                          final expenseCats = categories
                              .where(
                                (c) =>
                                    !c.isIncome &&
                                    !c.isTransfer &&
                                    !c.isSavings,
                              )
                              .toList();
                          final savingsCats = categories
                              .where((c) => c.isSavings)
                              .toList();
                          final transferCats = categories
                              .where((c) => c.isTransfer)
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

                          void sortBudgetCats(List<Category> list) {
                            list.sort((a, b) {
                              final fa = fillOf(a);
                              final fb = fillOf(b);
                              final ea = effOf(a);
                              final eb = effOf(b);

                              final aEmpty = fa <= 0 && !ea.hasTarget;
                              final bEmpty = fb <= 0 && !eb.hasTarget;
                              if (aEmpty != bEmpty) return aEmpty ? 1 : -1;

                              if (ea.hasTarget && eb.hasTarget) {
                                final ra = ea.amount <= 0
                                    ? 0.0
                                    : fa / ea.amount;
                                final rb = eb.amount <= 0
                                    ? 0.0
                                    : fb / eb.amount;
                                final byRatio = rb.compareTo(ra);
                                if (byRatio != 0) return byRatio;
                                return eb.amount.compareTo(ea.amount);
                              }

                              if (ea.hasTarget != eb.hasTarget) {
                                return ea.hasTarget ? -1 : 1;
                              }

                              return fb.compareTo(fa);
                            });
                          }

                          sortBudgetCats(expenseCats);
                          sortBudgetCats(savingsCats);

                          return ListView(
                            padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
                            children: [
                              if (expenseCats.isNotEmpty) ...[
                                Row(
                                  children: [
                                    const _SectionHeader(
                                      title: 'Expense Categories',
                                    ),
                                    const Spacer(),
                                    Text(
                                      appMode == AppMode.projection
                                          ? 'Expenses are items marked Paid in $monthLabel'
                                          : 'Expenses are actual spending in $monthLabel',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                ...expenseCats.map(
                                  (c) => _CategoryCard(
                                    key: ValueKey(c.id),
                                    category: c,
                                    details:
                                        detailsByCategory[c.id] ?? const [],
                                    emptyDetailText: emptyDetailText,
                                    budgetMonth: month,
                                    fillAmount: usePaidFill
                                        ? (paidProjectedByCategory[c.id] ?? 0)
                                        : (spentByCategory[c.id] ?? 0),
                                    projected: projectedByCategory[c.id] ?? 0,
                                    manualBudget: budgets[c.id] ?? 0,
                                    useProjectionDefault: useProjectionDefault,
                                    fillIsActual: !usePaidFill,
                                    yearMonth: ym,
                                  ),
                                ),
                                const SizedBox(height: 24),
                              ],
                              if (savingsCats.isNotEmpty) ...[
                                Row(
                                  children: [
                                    const _SectionHeader(
                                      title: 'Savings Categories',
                                    ),
                                    const Spacer(),
                                    Text(
                                      appMode == AppMode.projection
                                          ? 'Funded = items marked Paid in $monthLabel'
                                          : 'Funded = actual savings outflows in $monthLabel',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                ...savingsCats.map(
                                  (c) => _CategoryCard(
                                    key: ValueKey(c.id),
                                    category: c,
                                    details:
                                        detailsByCategory[c.id] ?? const [],
                                    emptyDetailText: emptyDetailText,
                                    budgetMonth: month,
                                    fillAmount: usePaidFill
                                        ? (paidProjectedByCategory[c.id] ?? 0)
                                        : (spentByCategory[c.id] ?? 0),
                                    projected: projectedByCategory[c.id] ?? 0,
                                    manualBudget: budgets[c.id] ?? 0,
                                    useProjectionDefault: useProjectionDefault,
                                    fillIsActual: !usePaidFill,
                                    treatOverAsDanger: false,
                                    yearMonth: ym,
                                  ),
                                ),
                                const SizedBox(height: 24),
                              ],
                              if (incomeCats.isNotEmpty) ...[
                                const _SectionHeader(
                                  title: 'Income Categories',
                                ),
                                const SizedBox(height: 10),
                                ...incomeCats.map(
                                  (c) => _CategoryCard(
                                    key: ValueKey(c.id),
                                    category: c,
                                    details:
                                        detailsByCategory[c.id] ?? const [],
                                    emptyDetailText: emptyDetailText,
                                    budgetMonth: month,
                                    fillAmount: 0,
                                    projected: 0,
                                    manualBudget: 0,
                                    useProjectionDefault: false,
                                    fillIsActual: true,
                                    showProgress: false,
                                    yearMonth: ym,
                                  ),
                                ),
                                const SizedBox(height: 24),
                              ],
                              if (transferCats.isNotEmpty) ...[
                                const _SectionHeader(title: 'Transfer'),
                                const SizedBox(height: 10),
                                ...transferCats.map(
                                  (c) => _CategoryCard(
                                    key: ValueKey(c.id),
                                    category: c,
                                    details:
                                        detailsByCategory[c.id] ?? const [],
                                    emptyDetailText: emptyDetailText,
                                    budgetMonth: month,
                                    fillAmount: 0,
                                    projected: 0,
                                    manualBudget: 0,
                                    useProjectionDefault: false,
                                    fillIsActual: true,
                                    showProgress: false,
                                    yearMonth: ym,
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (e, s) => Center(child: Text('Error: $e')),
                      );
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, s) => Center(child: Text('Error: $e')),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, s) => Center(child: Text('Error: $e')),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, stack) => Center(child: Text('Error: $err')),
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    );
  }
}

class _CategoryDetailItem {
  final DateTime date;
  final String description;
  final double amount;
  final TransactionType type;

  const _CategoryDetailItem({
    required this.date,
    required this.description,
    required this.amount,
    required this.type,
  });
}

class _CategoryCard extends ConsumerStatefulWidget {
  final Category category;
  final List<_CategoryDetailItem> details;
  final String emptyDetailText;
  final DateTime budgetMonth;
  final double fillAmount;
  final double projected;
  final double manualBudget;
  final bool useProjectionDefault;
  final bool fillIsActual;
  final bool showProgress;
  final bool treatOverAsDanger;
  final String yearMonth;

  const _CategoryCard({
    super.key,
    required this.category,
    required this.details,
    required this.emptyDetailText,
    required this.budgetMonth,
    required this.fillAmount,
    required this.projected,
    required this.manualBudget,
    required this.useProjectionDefault,
    required this.yearMonth,
    this.fillIsActual = true,
    this.showProgress = true,
    this.treatOverAsDanger = true,
  });

  @override
  ConsumerState<_CategoryCard> createState() => _CategoryCardState();
}

class _CategoryCardState extends ConsumerState<_CategoryCard> {
  late bool _expanded = SessionViewState.expandedCategoryIds.contains(
    widget.category.id,
  );

  @override
  Widget build(BuildContext context) {
    final category = widget.category;
    final fillAmount = widget.fillAmount;
    final projected = widget.projected;
    final manualBudget = widget.manualBudget;
    final useProjectionDefault = widget.useProjectionDefault;
    final showProgress = widget.showProgress;
    final treatOverAsDanger = widget.treatOverAsDanger;
    final yearMonth = widget.yearMonth;
    final colors = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();

    String money(double v) => formatMoney(
      v,
      symbol: settings.currencySymbol,
      showSymbol: settings.showCurrencySymbol,
      negativeFormat: settings.negativeFormat,
      decimals: 0,
    );

    final catColor = CategoryColor.parse(
      category.color,
      fallback: colors.primary,
    );

    final eff = effectiveTarget(
      categoryId: category.id,
      useProjectionAsDefault: useProjectionDefault,
      manualBudgets: {category.id: manualBudget},
      projectedByCategory: {category.id: projected},
    );

    final hasPlan = showProgress && eff.hasTarget;
    final progress = hasPlan ? (fillAmount / eff.amount).clamp(0.0, 1.5) : 0.0;
    final overPlan = hasPlan && fillAmount > eff.amount;
    final overWarn = overPlan && treatOverAsDanger;

    final sourceShort = switch (eff.source) {
      TargetSource.manual => 'Set',
      TargetSource.projection => 'Proj.',
      TargetSource.none => '',
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: colors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.border),
        ),
        child: InkWell(
          onTap: () => setState(() {
            _expanded = !_expanded;
            if (_expanded) {
              SessionViewState.expandedCategoryIds.add(widget.category.id);
            } else {
              SessionViewState.expandedCategoryIds.remove(widget.category.id);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      decoration: catColor.decoration(),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        category.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (showProgress)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: hasPlan
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    sourceShort,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: money(fillAmount),
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: overWarn
                                                ? colors.dangerColor
                                                : colors.textPrimary,
                                          ),
                                        ),
                                        TextSpan(
                                          text: ' / ${money(eff.amount)}',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            color: overWarn
                                                ? colors.dangerColor
                                                : colors.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              )
                            : (fillAmount > 0
                                  ? Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text: money(fillAmount),
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                              color: colors.textPrimary,
                                            ),
                                          ),
                                          TextSpan(
                                            text: ' / —',
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                              color: colors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : const SizedBox.shrink()),
                      ),
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 150),
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 20,
                        color: colors.textSecondary,
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_vert,
                        size: 20,
                        color: colors.textSecondary,
                      ),
                      onSelected: (value) async {
                        final repo = ref.read(categoryRepositoryProvider);

                        if (value == 'edit') {
                          showDialog(
                            context: context,
                            builder: (context) => AddCategoryDialog(
                              existing: category,
                              initialMonth: widget.budgetMonth,
                            ),
                          );
                        }

                        if (value == 'delete') {
                          final name = category.name;
                          final toRestore = category;

                          await repo.delete(category.id);
                          ref.invalidate(categoriesProvider);
                          ref.invalidate(categoryBudgetsProvider(yearMonth));
                          ref.invalidate(currentMonthCategoryBudgetsProvider);

                          if (!context.mounted) return;
                          showUndoSnackBar(
                            context,
                            message: '"$name" deleted',
                            onUndo: () async {
                              await repo.insert(toRestore);
                              ref.invalidate(categoriesProvider);
                            },
                          );
                        }
                      },
                      itemBuilder: (context) => [
                        const PopupMenuItem(value: 'edit', child: Text('Edit')),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            'Delete',
                            style: TextStyle(color: Colors.red),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (showProgress && hasPlan) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: SizedBox(
                      height: 6,
                      width: double.infinity,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.black.withValues(alpha: 0.08),
                          ),
                          FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: progress > 1 ? 1.0 : progress,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: overWarn
                                    ? null
                                    : (catColor.isGradient
                                          ? null
                                          : catColor.start),
                                gradient: overWarn
                                    ? const LinearGradient(
                                        colors: [
                                          Color(0xFFEF4444),
                                          Color(0xFFF87171),
                                        ],
                                      )
                                    : (catColor.isGradient
                                          ? LinearGradient(
                                              colors: [
                                                catColor.start,
                                                catColor.end!,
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
                ],
                if (_expanded) ...[
                  const SizedBox(height: 12),
                  Divider(height: 1, color: colors.border),
                  const SizedBox(height: 8),
                  _buildDetails(
                    colors: colors,
                    budget: hasPlan ? eff.amount : null,
                    treatOverAsDanger: treatOverAsDanger,
                    money: money,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetails({
    required AppColors colors,
    required double? budget,
    required bool treatOverAsDanger,
    required String Function(double) money,
  }) {
    // Expense and savings cards count expense-type items, matching the
    // card's spent/funded amount. Income and transfer cards list their
    // own income or transfer items for the month.
    final wantedType = widget.category.isTransfer
        ? TransactionType.transfer
        : widget.category.isIncome
        ? TransactionType.income
        : TransactionType.expense;
    final details = widget.details.where((d) => d.type == wantedType).toList();
    if (details.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          widget.emptyDetailText,
          style: TextStyle(fontSize: 13, color: colors.textSecondary),
        ),
      );
    }

    final showRemaining = budget != null;
    final headerStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: colors.textSecondary,
    );

    Widget row({
      required Widget date,
      required Widget description,
      required Widget amount,
      Widget? remaining,
    }) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            SizedBox(width: 90, child: date),
            Expanded(child: description),
            const SizedBox(width: 12),
            SizedBox(width: 100, child: amount),
            if (showRemaining) ...[
              const SizedBox(width: 12),
              SizedBox(width: 100, child: remaining),
            ],
          ],
        ),
      );
    }

    final rows = <Widget>[
      row(
        date: Text('Date', style: headerStyle),
        description: Text('Description', style: headerStyle),
        amount: Text('Amount', textAlign: TextAlign.right, style: headerStyle),
        remaining: Text(
          'Remaining',
          textAlign: TextAlign.right,
          style: headerStyle,
        ),
      ),
    ];

    var running = 0.0;
    for (final d in details) {
      running += d.amount;
      final left = showRemaining ? budget - running : 0.0;
      final dateStr =
          '${d.date.year}-${d.date.month.toString().padLeft(2, '0')}-${d.date.day.toString().padLeft(2, '0')}';
      rows.add(
        row(
          date: Text(
            dateStr,
            style: TextStyle(fontSize: 13, color: colors.textSecondary),
          ),
          description: Text(
            d.description,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          amount: Text(
            money(d.amount),
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          remaining: Text(
            money(left),
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: left < 0 && treatOverAsDanger
                  ? colors.dangerColor
                  : colors.textSecondary,
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}
