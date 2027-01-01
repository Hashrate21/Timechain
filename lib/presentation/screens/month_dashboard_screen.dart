import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/budget_target.dart';
import '../../core/utils/category_color.dart';
import '../../core/utils/money_format.dart';
import '../../domain/entities/actual_transaction.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/category.dart';
import '../../domain/entities/projected_transaction.dart';
import '../../domain/services/projection_service.dart';
import '../providers/app_providers.dart';
import '../session_view_state.dart';
import '../utils/plan_occurrence_helpers.dart';
import '../widgets/month_picker.dart';

/// "Month" dashboard for every app mode: one calendar month of budget, plan
/// and actuals, depending on the mode. Uses the shared focus month.
class MonthDashboardScreen extends ConsumerWidget {
  const MonthDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final month = ref.watch(focusMonthProvider);
    final ym = '${month.year}-${month.month.toString().padLeft(2, '0')}';

    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final mode = settings.appMode;
    final showActualData = mode != AppMode.projection;
    final showPlanData = mode != AppMode.actuals;

    final categoriesAsync = ref.watch(categoriesProvider);
    final AsyncValue<List<ActualTransaction>> transactionsAsync = showActualData
        ? ref.watch(actualTransactionsProvider)
        : const AsyncData(<ActualTransaction>[]);
    final AsyncValue<List<ProjectedTransaction>> templatesAsync = showPlanData
        ? ref.watch(projectedTransactionsProvider)
        : const AsyncData(<ProjectedTransaction>[]);
    final budgetsAsync = ref.watch(categoryBudgetsProvider(ym));
    final paidIds = showPlanData
        ? ref.watch(paidOccurrenceIdsProvider).valueOrNull ?? <String>{}
        : <String>{};
    final skippedIds = showPlanData
        ? ref.watch(skippedOccurrenceIdsProvider).valueOrNull ?? <String>{}
        : <String>{};
    final service = ref.watch(projectionServiceProvider);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final thisMonth = DateTime(now.year, now.month);
    final selected = DateTime(month.year, month.month);
    final phase = selected.isBefore(thisMonth)
        ? MonthPhase.past
        : selected.isAfter(thisMonth)
        ? MonthPhase.future
        : MonthPhase.current;

    // Same forward limit as Categories and Analytics: next month.
    final lastAllowed = DateTime(now.year, now.month + 1);
    final canForward = selected.isBefore(lastAllowed);

    final picker = Padding(
      padding: const EdgeInsets.fromLTRB(32, 8, 32, 12),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          MonthPicker(
            month: month,
            canForward: canForward,
            onChanged: (m) => setFocusMonth(ref, m),
          ),
          Text(
            switch (phase) {
              MonthPhase.past => 'Past month',
              MonthPhase.current => 'This month',
              MonthPhase.future => showPlanData
                  ? 'Future month · plan only'
                  : 'Future month',
            },
            style: TextStyle(fontSize: 13, color: colors.textSecondary),
          ),
        ],
      ),
    );

    Widget loadingOrError(Object? error) => Expanded(
      child: Center(
        child: error == null
            ? const CircularProgressIndicator()
            : Text(
                'Could not load this month: $error',
                style: TextStyle(color: colors.textSecondary),
              ),
      ),
    );

    final categories = categoriesAsync.valueOrNull;
    final transactions = transactionsAsync.valueOrNull;
    final templates = templatesAsync.valueOrNull;
    final budgets = budgetsAsync.valueOrNull;
    if (categories == null ||
        transactions == null ||
        templates == null ||
        budgets == null) {
      final error =
          categoriesAsync.error ??
          transactionsAsync.error ??
          templatesAsync.error ??
          budgetsAsync.error;
      return Column(children: [picker, loadingOrError(error)]);
    }

    final data = _MonthData.build(
      month: selected,
      phase: phase,
      today: today,
      categories: categories,
      transactions: transactions,
      templates: templates,
      budgets: budgets,
      paidIds: paidIds,
      skippedIds: skippedIds,
      settings: settings,
      service: service,
    );

    return Column(
      children: [
        picker,
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final left = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SummaryStrip(data: data, settings: settings),
                    const SizedBox(height: 16),
                    _CategoriesCard(data: data, settings: settings),
                  ],
                );
                final right = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!data.actualsOnly) ...[
                      _ComingCard(data: data, settings: settings),
                      const SizedBox(height: 16),
                    ],
                    _BiggestCard(data: data, settings: settings),
                  ],
                );
                if (constraints.maxWidth < 960) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [left, const SizedBox(height: 16), right],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: left),
                    const SizedBox(width: 16),
                    SizedBox(width: 340, child: right),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _CategoryRow {
  final Category category;
  final double? budget;
  final double planned;
  final double actual;
  final List<PlanItem> plan;
  final List<ActualTransaction> transactions;

  const _CategoryRow({
    required this.category,
    required this.budget,
    required this.planned,
    required this.actual,
    required this.plan,
    required this.transactions,
  });

  double get paid => plan.fold(
    0.0,
    (sum, p) => sum + (p.status == PlanStatus.paid ? p.occurrence.amount : 0),
  );
}

class _MonthData {
  final DateTime month;
  final MonthPhase phase;
  final DateTime today;
  final List<_CategoryRow> expenses;
  final List<_CategoryRow> savings;
  final List<_CategoryRow> income;
  final List<PlanItem> planItems;
  final List<ActualTransaction> expenseTransactions;
  final Map<String, Category> categoryById;
  final AppMode mode;

  const _MonthData({
    required this.mode,
    required this.month,
    required this.phase,
    required this.today,
    required this.expenses,
    required this.savings,
    required this.income,
    required this.planItems,
    required this.expenseTransactions,
    required this.categoryById,
  });

  bool get future => phase == MonthPhase.future;
  bool get actualsOnly => mode == AppMode.actuals;

  /// Projection-only always shows the plan; Combined shows it for future months.
  bool get usePlan =>
      mode == AppMode.projection || (future && mode == AppMode.combined);
  bool get showActual =>
      mode == AppMode.actuals || (mode == AppMode.combined && !future);

  static double _sum(
    Iterable<_CategoryRow> rows,
    double Function(_CategoryRow) f,
  ) => rows.fold(0.0, (s, r) => s + f(r));

  double get incomeActual => _sum(income, (r) => r.actual);
  double get incomePlanned => _sum(income, (r) => r.planned);
  double get expenseActual => _sum(expenses, (r) => r.actual);
  double get expensePlanned => _sum(expenses, (r) => r.planned);
  double get expenseBudget => _sum(expenses, (r) => r.budget ?? 0);
  double get savingsActual => _sum(savings, (r) => r.actual);
  double get savingsPlanned => _sum(savings, (r) => r.planned);
  double get savingsBudget => _sum(savings, (r) => r.budget ?? 0);
  double get incomeBudget => _sum(income, (r) => r.budget ?? 0);

  // Paid planned items, skipping skipped occurrences because their status
  // takes precedence over Paid, as it does in Still Coming.
  static double _paid(Iterable<_CategoryRow> rows) => rows.fold(
    0.0,
    (sum, row) =>
        sum +
        row.plan.fold(
          0.0,
          (total, p) =>
              total + (p.status == PlanStatus.paid ? p.occurrence.amount : 0),
        ),
  );

  double get incomePaid => _paid(income);
  double get expensePaid => _paid(expenses);
  double get savingsPaid => _paid(savings);
  double get netPaid => incomePaid - expensePaid - savingsPaid;

  double get netActual => incomeActual - expenseActual - savingsActual;
  double get netPlanned => incomePlanned - expensePlanned - savingsPlanned;

  static _MonthData build({
    required DateTime month,
    required MonthPhase phase,
    required DateTime today,
    required List<Category> categories,
    required List<ActualTransaction> transactions,
    required List<ProjectedTransaction> templates,
    required Map<String, double> budgets,
    required Set<String> paidIds,
    required Set<String> skippedIds,
    required AppSettings settings,
    required ProjectionService service,
  }) {
    final categoryById = {for (final c in categories) c.id: c};
    final monthStart = DateTime(month.year, month.month, 1);
    final monthEnd = DateTime(month.year, month.month + 1, 0);

    // Paid / skipped come from the same per-occurrence marks the Projection
    // timeline and Schedule use. Nothing is matched automatically.
    final planItems = expandPlanItems(
      templates: templates,
      start: monthStart,
      end: monthEnd,
      today: today,
      categoryById: categoryById,
      paidIds: paidIds,
      skippedIds: skippedIds,
      service: service,
      phaseOverride: phase,
    );

    final monthTransactions = transactions.where((t) {
      return t.type != TransactionType.transfer &&
          t.date.year == month.year &&
          t.date.month == month.month;
    }).toList();

    // Planned totals skip skipped items, like Outlook and Categories.
    final projectedByCategory = <String, double>{};
    for (final p in planItems) {
      if (p.status == PlanStatus.skipped) continue;
      projectedByCategory[p.occurrence.categoryId] =
          (projectedByCategory[p.occurrence.categoryId] ?? 0) +
          p.occurrence.amount;
    }

    final useProjectionDefault =
        settings.appMode != AppMode.actuals &&
        settings.useProjectionAsDefaultTarget;

    final rows = <_CategoryRow>[];
    for (final c in categories) {
      if (c.isTransfer) continue;
      final plan = planItems
          .where((p) => p.occurrence.categoryId == c.id)
          .toList();
      final txs = monthTransactions.where((t) => t.categoryId == c.id).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      final actual = txs.fold(0.0, (s, t) => s + t.amount);
      final planned = projectedByCategory[c.id] ?? 0.0;
      final target = effectiveTarget(
        categoryId: c.id,
        useProjectionAsDefault: useProjectionDefault,
        manualBudgets: budgets,
        projectedByCategory: projectedByCategory,
      );
      if (!target.hasTarget &&
          isZeroAmount(planned) &&
          isZeroAmount(actual) &&
          plan.isEmpty &&
          txs.isEmpty) {
        continue;
      }
      rows.add(
        _CategoryRow(
          category: c,
          budget: target.hasTarget ? target.amount : null,
          planned: planned,
          actual: actual,
          plan: plan,
          transactions: txs,
        ),
      );
    }

    int byOrder(_CategoryRow a, _CategoryRow b) {
      final s = a.category.sortOrder.compareTo(b.category.sortOrder);
      if (s != 0) return s;
      return a.category.name.toLowerCase().compareTo(
        b.category.name.toLowerCase(),
      );
    }

    final expenses = rows.where((r) => r.category.isExpense).toList()
      ..sort(byOrder);
    final savings = rows.where((r) => r.category.isSavings).toList()
      ..sort(byOrder);
    final income = rows
        .where((r) => r.category.isIncome && !r.category.isTransfer)
        .toList()
      ..sort(byOrder);

    final expenseTransactions = monthTransactions.where((t) {
      if (t.type != TransactionType.expense) return false;
      final cat = categoryById[t.categoryId];
      return cat == null || (!cat.isSavings && !cat.isTransfer);
    }).toList();

    return _MonthData(
      mode: settings.appMode,
      month: month,
      phase: phase,
      today: today,
      expenses: expenses,
      savings: savings,
      income: income,
      planItems: planItems,
      expenseTransactions: expenseTransactions,
      categoryById: categoryById,
    );
  }
}

// ---------------------------------------------------------------------------
// Shared bits
// ---------------------------------------------------------------------------

class _Money {
  final AppSettings settings;
  const _Money(this.settings);

  String call(double v) => formatMoneyFromSettings(v, settings);
}

class _Card extends StatelessWidget {
  final String? title;
  final String? sub;
  final Widget? right;
  final Widget child;

  const _Card({this.title, this.sub, this.right, required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title!,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                    if (sub != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        sub!,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
                ?right,
              ],
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  final double value;
  final double max;
  final Color color;
  final double? ghostValue;

  const _Bar({
    required this.value,
    required this.max,
    required this.color,
    this.ghostValue,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final pct = max > 0 ? (value / max).clamp(0.0, 1.0) : 0.0;
    if (ghostValue != null) {
      final ghost = max > 0 ? (ghostValue! / max).clamp(0.0, 1.0) : 0.0;
      return ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: Container(
          height: 6,
          color: colors.border,
          child: Stack(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  key: const ValueKey('month-planned-ghost'),
                  widthFactor: ghost,
                  heightFactor: 1,
                  child: Container(color: colors.primary.withValues(alpha: 0.4)),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  key: const ValueKey('month-paid-fill'),
                  widthFactor: pct,
                  heightFactor: 1,
                  child: Container(color: color),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: Container(
        height: 6,
        color: colors.border,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: pct,
          child: Container(color: color),
        ),
      ),
    );
  }
}

class _LimitedAmount extends StatelessWidget {
  final double maxWidth;
  final String text;
  final TextStyle style;

  const _LimitedAmount({
    required this.maxWidth,
    required this.text,
    required this.style,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Text(text, maxLines: 1, softWrap: false, style: style),
      ),
    );
  }
}

class _EmptyNote extends StatelessWidget {
  final String text;
  const _EmptyNote(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          color: AppColors.of(context).textSecondary,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Summary strip
// ---------------------------------------------------------------------------

class _SummaryStrip extends StatelessWidget {
  final _MonthData data;
  final AppSettings settings;

  const _SummaryStrip({required this.data, required this.settings});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final future = data.usePlan;
    final current =
        data.phase == MonthPhase.current && data.mode == AppMode.combined;

    final inc = future ? data.incomePlanned : data.incomeActual;
    final exp = future ? data.expensePlanned : data.expenseActual;
    final sav = future ? data.savingsPlanned : data.savingsActual;
    final net = future ? data.netPlanned : data.netActual;

    String? plannedNote(double planned) =>
        current ? 'Planned ${_Money(settings)(planned)}' : null;

    final tiles = <Widget>[
      _SummaryTile(
        label: 'Income',
        main: inc,
        of: data.incomeBudget > 0 ? data.incomeBudget : null,
        ofLabel: 'budget',
        fallbackNote: future ? 'planned' : 'received',
        bar: inc,
        max: data.incomeBudget > 0 ? data.incomeBudget : inc,
        color: colors.successColor,
        note: plannedNote(data.incomePlanned),
        settings: settings,
      ),
      _SummaryTile(
        label: 'Expenses',
        main: exp,
        of: data.expenseBudget > 0 ? data.expenseBudget : null,
        ofLabel: 'budget',
        fallbackNote: future ? 'planned' : null,
        bar: exp,
        max: data.expenseBudget > 0 ? data.expenseBudget : exp,
        color: data.expenseBudget > 0 && exp > data.expenseBudget
            ? colors.dangerColor
            : colors.primary,
        note: plannedNote(data.expensePlanned),
        settings: settings,
      ),
      _SummaryTile(
        label: 'Savings',
        main: sav,
        of: data.savingsBudget > 0 ? data.savingsBudget : null,
        ofLabel: 'budget',
        fallbackNote: future ? 'planned' : null,
        bar: sav,
        max: data.savingsBudget > 0 ? data.savingsBudget : sav,
        color: colors.primary,
        note: plannedNote(data.savingsPlanned),
        settings: settings,
      ),
      _SummaryTile(
        label: 'Net',
        main: net,
        of: null,
        ofLabel: '',
        fallbackNote: future ? 'planned' : 'income − expenses − savings',
        bar: net > 0 ? net : 0,
        max: inc > 0 ? inc : 1,
        color: net >= 0 ? colors.successColor : colors.dangerColor,
        mainColor: net >= 0 ? colors.successColor : colors.dangerColor,
        note: plannedNote(data.netPlanned),
        settings: settings,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (data.mode == AppMode.projection) {
          final narrow = constraints.maxWidth < 680;
          final width = narrow
              ? (constraints.maxWidth - 12) / 2
              : (constraints.maxWidth - 36) / 4;
          final paidTiles = _projectionTiles(context, width);
          // Use the same responsive arrangement as the other modes.
          return _layoutTiles(paidTiles, narrow);
        }
        return _layoutTiles(tiles, constraints.maxWidth < 680);
      },
    );
  }

  Widget _layoutTiles(List<Widget> tiles, bool narrow) {
    if (narrow) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: tiles[0]),
              const SizedBox(width: 12),
              Expanded(child: tiles[1]),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: tiles[2]),
              const SizedBox(width: 12),
              Expanded(child: tiles[3]),
            ],
          ),
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: tiles[i]),
          ],
        ],
      ),
    );
  }

  List<Widget> _projectionTiles(BuildContext context, double width) {
    final colors = AppColors.of(context);
    final inc = data.incomePaid;
    final exp = data.expensePaid;
    final sav = data.savingsPaid;
    final net = data.netPaid;

    _SummaryTile tile({
      required String label,
      required double paid,
      required double planned,
      double budget = 0,
      Color? color,
    }) {
      final nothingPlanned = isZeroAmount(planned);
      return _SummaryTile(
        label: label,
        main: paid,
        of: nothingPlanned ? null : planned,
        ofLabel: 'planned',
        fallbackNote: nothingPlanned ? 'planned' : null,
        bar: paid,
        max: planned > 0 ? planned : 0,
        color: budget > 0 && paid > budget
            ? colors.dangerColor
            : (color ?? colors.primary),
        settings: settings,
        extraBudget: !nothingPlanned && budget > 0 ? budget : null,
        tileWidth: width,
      );
    }

    return [
      tile(
        label: 'Income',
        paid: inc,
        planned: data.incomePlanned,
        color: colors.successColor,
      ),
      tile(
        label: 'Expenses',
        paid: exp,
        planned: data.expensePlanned,
        budget: data.expenseBudget,
      ),
      tile(
        label: 'Savings',
        paid: sav,
        planned: data.savingsPlanned,
        budget: data.savingsBudget,
      ),
      _SummaryTile(
        label: 'Net',
        main: net,
        of: isZeroAmount(data.netPlanned) ? null : data.netPlanned,
        ofLabel: 'planned',
        fallbackNote: 'of — planned',
        bar: net > 0 ? net : 0,
        max: data.netPlanned > 0 ? data.netPlanned : 0,
        color: net >= 0 ? colors.successColor : colors.dangerColor,
        mainColor: net >= 0 ? colors.successColor : colors.dangerColor,
        settings: settings,
      ),
    ];
  }
}

class _SummaryTile extends StatelessWidget {
  final String label;
  final double main;
  final double? of;
  final String ofLabel;
  final String? fallbackNote;
  final double bar;
  final double max;
  final Color color;
  final Color? mainColor;
  final String? note;
  final AppSettings settings;
  final double? extraBudget;
  final double? tileWidth;

  const _SummaryTile({
    required this.label,
    required this.main,
    required this.of,
    required this.ofLabel,
    required this.fallbackNote,
    required this.bar,
    required this.max,
    required this.color,
    required this.settings,
    this.mainColor,
    this.note,
    this.extraBudget,
    this.tileWidth,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final money = _Money(settings);
    final zero = isZeroAmount(main);
    String? secondary = of != null
        ? 'of ${money(of!)} $ofLabel'
        : fallbackNote;
    if (secondary != null && extraBudget != null && tileWidth != null) {
      final withBudget = '$secondary · ${money(extraBudget!)} budget';
      var style = DefaultTextStyle.of(context).style.merge(
        TextStyle(fontSize: 12, color: colors.textSecondary),
      );
      if (MediaQuery.boldTextOf(context)) {
        style = style.copyWith(fontWeight: FontWeight.bold);
      }
      final painter = TextPainter(
        text: TextSpan(text: withBudget, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      // 14px padding and a 1px border on each side, plus a small tolerance.
      final available = tileWidth! - 28 - 2 - 2;
      if (painter.width <= available) secondary = withBudget;
      painter.dispose();
    }

    final scaler = MediaQuery.textScalerOf(context);
    Widget line(String? text, TextStyle style) {
      final fontSize = style.fontSize!;
      return SizedBox(
        width: double.infinity,
        height: (scaler.scale(fontSize) * 1.35).ceilToDouble(),
        child: text == null || text.isEmpty
            ? null
            : FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  text,
                  maxLines: 1,
                  softWrap: false,
                  style: style.copyWith(height: 1.35),
                ),
              ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(
            label,
            TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          line(
            zero ? '—' : money(main),
            TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: zero
                  ? colors.textSecondary
                  : (mainColor ?? colors.textPrimary),
            ),
          ),
          line(
            secondary,
            TextStyle(fontSize: 12, color: colors.textSecondary),
          ),
          const SizedBox(height: 8),
          _Bar(value: zero ? 0 : bar, max: max, color: color),
          const SizedBox(height: 6),
          line(
            note,
            TextStyle(fontSize: 11.5, color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Categories
// ---------------------------------------------------------------------------

class _CategoriesCard extends ConsumerStatefulWidget {
  final _MonthData data;
  final AppSettings settings;

  const _CategoriesCard({required this.data, required this.settings});

  @override
  ConsumerState<_CategoriesCard> createState() => _CategoriesCardState();
}

class _TableColumns {
  final double number;
  final double bar;
  final bool showBar;
  final bool showPlanned;
  final bool showPaid;

  const _TableColumns({
    required this.number,
    required this.bar,
    required this.showBar,
    required this.showPlanned,
    this.showPaid = false,
  });

  /// Picks columns from the table's width. The Category column keeps at least
  /// 140px at normal window sizes. Narrower tables drop the bar first, then
  /// the Planned column.
  factory _TableColumns.forWidth(
    double width, {
    required bool future,
    required double textScale,
    AppMode mode = AppMode.combined,
  }) {
    // Row padding plus a small tolerance so rounding never overflows.
    final available = width - 20 - 4;
    const categoryMin = 140.0;
    const bar = 150.0;
    final normal = 92.0 * textScale;
    final compact = 80.0 * textScale;
    final showActual =
        mode == AppMode.actuals || (mode == AppMode.combined && !future);
    final solo = mode != AppMode.combined;

    if (mode == AppMode.projection) {
      // Projection Only: Budget, Planned, Paid, Left. Compact the columns
      // first, then drop Paid (the bar still shows paid progress), then the bar.
      _TableColumns projection(
        double n, {
        bool barOn = false,
        bool paid = false,
      }) => _TableColumns(
        number: n,
        bar: bar,
        showBar: barOn,
        showPlanned: true,
        showPaid: paid,
      );

      if (available >= categoryMin + normal * 4 + 12 + bar) {
        return projection(normal, barOn: true, paid: true);
      }
      if (available >= categoryMin + compact * 4 + 12 + bar) {
        return projection(compact, barOn: true, paid: true);
      }
      if (available >= categoryMin + compact * 3 + 12 + bar) {
        return projection(compact, barOn: true);
      }
      // Without the bar, show the Paid column again if the four amounts fit.
      if (available >= categoryMin + compact * 4) {
        return projection(compact, paid: true);
      }
      if (available >= categoryMin + compact * 3) {
        return projection(compact);
      }
      final usable = available > 0 ? available : 0.0;
      final wanted = (usable - categoryMin) / 3;
      if (wanted >= 60) return projection(wanted);
      return projection(usable / (3 + 1.6));
    }

    int count(bool planned) {
      // Solo modes always keep their one value column (Planned or Actual).
      final showPlanned =
          mode == AppMode.projection || (mode == AppMode.combined && planned);
      return 2 + (showPlanned ? 1 : 0) + (showActual ? 1 : 0);
    }

    _TableColumns make(double n, {bool barOn = false, bool planned = true}) =>
        _TableColumns(
          number: n,
          bar: bar,
          showBar: barOn,
          showPlanned:
              mode == AppMode.projection ||
              (mode == AppMode.combined && planned),
        );

    if (available >= categoryMin + normal * count(true) + 12 + bar) {
      return make(normal, barOn: true);
    }
    if (available >= categoryMin + normal * count(true)) {
      return make(normal);
    }
    if (available >= categoryMin + compact * count(true)) {
      return make(compact);
    }
    final remaining = count(false);
    if (!solo && available >= categoryMin + compact * remaining) {
      return make(compact, planned: false);
    }
    // Only reached below the app's minimum window width.
    final usable = available > 0 ? available : 0.0;
    final wanted = (usable - categoryMin) / remaining;
    if (wanted >= 60) {
      return make(wanted, planned: false);
    }
    return make(usable / (remaining + 1.6), planned: false);
  }
}

class _CategoriesCardState extends ConsumerState<_CategoriesCard> {
  _TableColumns _cols = const _TableColumns(
    number: 92,
    bar: 150,
    showBar: true,
    showPlanned: true,
  );

  double get _wBudget => _cols.number;
  double get _wPlanned => _cols.number;
  double get _wActual => _cols.number;
  double get _wLeft => _cols.number;
  double get _wBar => _cols.bar;

  Widget _singleLine(String text, TextStyle style, {bool left = false}) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: left ? Alignment.centerLeft : Alignment.centerRight,
      child: Text(text, maxLines: 1, softWrap: false, style: style),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final data = widget.data;
    final future = data.future;

    final empty =
        data.expenses.isEmpty && data.savings.isEmpty && data.income.isEmpty;

    return _Card(
      title: 'Categories',
      sub: data.actualsOnly
          ? 'Budget, actual and what\'s left'
          : data.usePlan
          ? 'Budget, planned and what\'s left'
          : 'Budget, planned, actual and what\'s left',
      right: Text(
        'Click a row to see what\'s behind it',
        style: TextStyle(fontSize: 12, color: colors.textSecondary),
      ),
      child: empty
          ? const _EmptyNote('Nothing budgeted, planned or spent this month.')
          : Container(
              decoration: BoxDecoration(
                border: Border.all(color: colors.border),
                borderRadius: BorderRadius.circular(8),
              ),
              clipBehavior: Clip.antiAlias,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
                  _cols = _TableColumns.forWidth(
                    constraints.maxWidth,
                    future: future,
                    mode: data.mode,
                    textScale: scale < 1 ? 1 : scale,
                  );
                  return Column(
                    children: [
                      _header(),
                      for (final r in data.expenses) _row(r),
                      if (data.expenses.isNotEmpty) _totalRow(),
                      for (final r in data.savings) _row(r),
                      for (final r in data.income) _row(r),
                    ],
                  );
                },
              ),
            ),
    );
  }

  Widget _header() {
    final colors = AppColors.of(context);
    final future = widget.data.usePlan;
    final showActual = widget.data.showActual;
    const style = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: Colors.white,
    );
    Widget h(String text, double width, {bool left = false}) => SizedBox(
      width: width,
      child: Padding(
        padding: EdgeInsets.only(left: left ? 0 : 4),
        child: _singleLine(text, style, left: left),
      ),
    );
    return Container(
      color: colors.primary,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Category',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          h('Budget', _wBudget),
          if (_cols.showPlanned) h('Planned', _wPlanned),
          if (_cols.showPaid) h('Paid', _cols.number),
          if (showActual) h('Actual', _wActual),
          h('Left', _wLeft),
          if (_cols.showBar) ...[
            const SizedBox(width: 12),
            h(
              widget.data.mode == AppMode.projection
                  ? 'Paid vs budget'
                  : future
                  ? 'Planned vs budget'
                  : 'Spent vs budget',
              _wBar,
              left: true,
            ),
          ],
        ],
      ),
    );
  }

  Widget _amount(double? v, double width, {bool bold = false}) {
    final colors = AppColors.of(context);
    final empty = v == null || isZeroAmount(v);
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.only(left: 4),
        child: _singleLine(
          empty ? '—' : _Money(widget.settings)(v),
          TextStyle(
            fontSize: 13,
            fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
            color: empty ? colors.textSecondary : colors.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _leftCell(double? left, {required bool income, bool bold = false}) {
    final colors = AppColors.of(context);
    Color color;
    if (left == null || isZeroAmount(left)) {
      color = colors.textSecondary;
    } else if (income) {
      // For income, receiving more than budgeted is good.
      color = left < 0 ? colors.successColor : colors.warningColor;
    } else {
      color = left < 0 ? colors.dangerColor : colors.successColor;
    }
    return SizedBox(
      width: _wLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 4),
        child: _singleLine(
          left == null || isZeroAmount(left) ? '—' : _Money(widget.settings)(left),
          TextStyle(
            fontSize: 13,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }

  Widget _row(_CategoryRow r) {
    final colors = AppColors.of(context);
    final data = widget.data;
    final future = data.usePlan;
    final showActual = data.showActual;
    final open = SessionViewState.monthDashboardExpandedIds.contains(
      r.category.id,
    );
    final used = future ? r.planned : r.actual;
    final income = r.category.isIncome;
    final left = r.budget == null ? null : r.budget! - used;
    final projection = data.mode == AppMode.projection;
    final barValue = projection ? r.paid : used;
    final barMax = r.budget ?? (projection && r.planned > 0 ? r.planned : null);
    final over = projection
        ? r.budget != null && r.paid > r.budget! + 0.005
        : r.budget != null && used > r.budget! + 0.005;

    final catColor = CategoryColor.parse(
      r.category.color,
      fallback: colors.primary,
    ).start;

    return Column(
      children: [
        InkWell(
          onTap: () {
            setState(() {
              final ids = SessionViewState.monthDashboardExpandedIds;
              if (!ids.remove(r.category.id)) ids.add(r.category.id);
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      AnimatedRotation(
                        turns: open ? 0.25 : 0,
                        duration: const Duration(milliseconds: 150),
                        child: Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: catColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Tooltip(
                          message: r.category.isSavings
                              ? '${r.category.name} (savings)'
                              : r.category.name,
                          waitDuration: const Duration(milliseconds: 600),
                          child: Text.rich(
                            TextSpan(
                              text: r.category.name,
                              children: [
                                if (r.category.isSavings)
                                  TextSpan(
                                    text: '  savings',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: income
                                  ? colors.successColor
                                  : colors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                _amount(r.budget, _wBudget),
                if (_cols.showPlanned) _amount(r.planned, _wPlanned),
                if (_cols.showPaid) _amount(r.paid, _cols.number),
                if (showActual) _amount(r.actual, _wActual),
                _leftCell(left, income: income),
                if (_cols.showBar) ...[
                    const SizedBox(width: 12),
                    SizedBox(
                      width: _wBar,
                      child: barMax == null
                          ? Text(
                              income ? '' : 'No budget',
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textSecondary,
                              ),
                            )
                          : Row(
                              children: [
                                Expanded(
                                  child: _Bar(
                                    value: barValue,
                                    max: barMax,
                                    ghostValue: projection ? r.planned : null,
                                    color: over && !income
                                        ? colors.dangerColor
                                        : colors.primary,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 40,
                                  child: Text(
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.clip,
                                    '${(barValue / barMax * 100).round()}%',
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: over && !income
                                          ? colors.dangerColor
                                          : colors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                ],
              ],
            ),
          ),
        ),
        if (open) _expanded(r),
      ],
    );
  }

  Widget _totalRow() {
    final colors = AppColors.of(context);
    final data = widget.data;
    final future = data.usePlan;
    final showActual = data.showActual;
    final budget = data.expenseBudget;
    final used = future ? data.expensePlanned : data.expenseActual;
    final left = budget > 0 ? budget - used : null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 30),
              child: _singleLine(
                'Total Expenses',
                TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
                left: true,
              ),
            ),
          ),
          _amount(budget, _wBudget, bold: true),
          if (_cols.showPlanned)
            _amount(data.expensePlanned, _wPlanned, bold: true),
          if (_cols.showPaid)
            _amount(data.expensePaid, _cols.number, bold: true),
          if (showActual) _amount(data.expenseActual, _wActual, bold: true),
          _leftCell(left, income: false, bold: true),
          if (_cols.showBar) ...[
            const SizedBox(width: 12),
            SizedBox(width: _wBar),
          ],
        ],
      ),
    );
  }

  Widget _expanded(_CategoryRow r) {
    final colors = AppColors.of(context);
    final showActual = widget.data.showActual;
    final actualsOnly = widget.data.actualsOnly;
    final money = _Money(widget.settings);

    Widget block(String title, List<Widget> lines, String empty) => Padding(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors.primary,
            ),
          ),
          const SizedBox(height: 4),
          if (lines.isEmpty)
            Text(
              empty,
              style: TextStyle(fontSize: 12.5, color: colors.textSecondary),
            )
          else
            ...lines,
        ],
      ),
    );

    Widget line(
      DateTime date,
      String desc,
      double amount, {
      PlanStatus? status,
      bool income = false,
    }) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.border)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Row(
              children: [
                SizedBox(
                  width: status != null && constraints.maxWidth < 280
                      ? constraints.maxWidth * 0.17
                      : 52,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      shortMonthDay(date),
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: status != null
                      ? NameWithStatus(
                          name: desc,
                          status: status,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: colors.textPrimary,
                          ),
                        )
                      : Text(
                          desc,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: colors.textPrimary,
                          ),
                      ),
                ),
                const SizedBox(width: 8),
                _LimitedAmount(
                  maxWidth: constraints.maxWidth * 0.32,
                  text: isZeroAmount(amount) ? '—' : money(amount),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isZeroAmount(amount)
                        ? colors.textSecondary
                        : income
                        ? colors.successColor
                        : colors.textPrimary,
                  ),
                ),
              ],
            );
          },
        ),
      );
    }

    final plannedBlock = block(
            'Planned items',
            [
              for (final p in r.plan)
                line(
                  p.occurrence.date,
                  p.occurrence.name,
                  p.occurrence.amount,
                  status: p.status,
                  income: p.isIncome,
                ),
            ],
            'No planned items',
          );
    final transactionsBlock = block(
              'Transactions',
              [
                for (final t in r.transactions)
                  line(
                    t.date,
                    t.name,
                    t.amount,
                    income: t.type == TransactionType.income,
                  ),
              ],
              'No transactions this month',
            );
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 640;
        return Container(
          width: double.infinity,
          color: colors.background,
          padding: EdgeInsets.fromLTRB(stacked ? 14 : 40, 10, 14, 14),
          child: actualsOnly
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [transactionsBlock],
                )
              : stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    plannedBlock,
                    if (showActual) ...[
                      const SizedBox(height: 12),
                      transactionsBlock,
                    ],
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: plannedBlock),
                    if (showActual) ...[
                      const SizedBox(width: 28),
                      Expanded(child: transactionsBlock),
                    ],
                  ],
                ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Right rail
// ---------------------------------------------------------------------------

class _ComingCard extends StatelessWidget {
  final _MonthData data;
  final AppSettings settings;

  const _ComingCard({required this.data, required this.settings});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final money = _Money(settings);
    final phase = data.phase;

    final items =
        data.planItems.where((p) {
          switch (phase) {
            case MonthPhase.past:
              return p.status == PlanStatus.skipped ||
                  p.status == PlanStatus.neverPaid;
            case MonthPhase.current:
              return p.status == PlanStatus.coming ||
                  p.status == PlanStatus.overdue;
            case MonthPhase.future:
              return p.status != PlanStatus.skipped;
          }
        }).toList()..sort(
          (a, b) => a.occurrence.date.compareTo(b.occurrence.date),
        );

    final title = switch (phase) {
      MonthPhase.past => 'Never Paid / Skipped',
      MonthPhase.current => 'Still Coming',
      MonthPhase.future => 'Planned This Month',
    };
    final sub = switch (phase) {
      MonthPhase.past => 'Planned items that weren\'t marked paid',
      MonthPhase.current => 'Planned, not marked paid yet',
      MonthPhase.future => 'Everything on the plan for this month',
    };
    final expenseTotal = items
        .where((p) => p.isExpense)
        .fold(0.0, (s, p) => s + p.occurrence.amount);
    final hasOverdue = items.any((p) => p.status == PlanStatus.overdue);

    return _Card(
      title: title,
      sub: sub,
      right: items.isEmpty || isZeroAmount(expenseTotal)
          ? null
          : Text(
              '${money(expenseTotal)} in expenses',
              style: TextStyle(fontSize: 12, color: colors.textSecondary),
            ),
      child: items.isEmpty
          ? _EmptyNote(
              phase == MonthPhase.past
                  ? 'Every planned item was marked paid.'
                  : 'Nothing left on the plan for this month.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < items.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      border: i == items.length - 1
                          ? null
                          : Border(bottom: BorderSide(color: colors.border)),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final item = items[i];
                        final showStatus = phase != MonthPhase.future;
                        return Row(
                          children: [
                            SizedBox(
                              width: constraints.maxWidth < 280
                                  ? constraints.maxWidth * 0.17
                                  : 50,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  shortMonthDay(item.occurrence.date),
                                  maxLines: 1,
                                  softWrap: false,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (showStatus)
                                    NameWithStatus(
                                      name: item.occurrence.name,
                                      status: item.status,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: colors.textPrimary,
                                      ),
                                    )
                                  else
                                    Text(
                                      item.occurrence.name,
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                  Text(
                                    data
                                            .categoryById[item
                                                .occurrence
                                                .categoryId]
                                            ?.name ??
                                        '',
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            _LimitedAmount(
                              maxWidth: constraints.maxWidth * 0.34,
                              text: isZeroAmount(item.occurrence.amount)
                                  ? '—'
                                  : money(item.occurrence.amount),
                              style: TextStyle(
                                fontSize: 13,
                                color: isZeroAmount(item.occurrence.amount)
                                    ? colors.textSecondary
                                    : item.isIncome
                                    ? colors.successColor
                                    : colors.textPrimary,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                if (phase == MonthPhase.current && hasOverdue) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: colors.warningColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: colors.warningColor.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      'Overdue items stay here, marked, until they\'re marked paid or skipped.',
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _BiggestCard extends StatelessWidget {
  final _MonthData data;
  final AppSettings settings;

  const _BiggestCard({required this.data, required this.settings});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final money = _Money(settings);
    final planned = data.usePlan;

    final rows = <(DateTime, String, String, double)>[];
    if (planned) {
      for (final p in data.planItems) {
        if (!p.isExpense || p.status == PlanStatus.skipped) continue;
        rows.add((
          p.occurrence.date,
          p.occurrence.name,
          data.categoryById[p.occurrence.categoryId]?.name ?? '',
          p.occurrence.amount,
        ));
      }
    } else {
      for (final t in data.expenseTransactions) {
        if (t.amount <= 0) continue;
        rows.add((
          t.date,
          t.name,
          data.categoryById[t.categoryId]?.name ?? '',
          t.amount,
        ));
      }
    }
    rows.sort((a, b) => b.$4.compareTo(a.$4));
    final top = rows.take(5).toList();

    return _Card(
      title: planned ? 'Biggest Planned Items' : 'Biggest Spending',
      sub: planned ? 'Top 5 planned expenses' : 'Top 5 transactions',
      child: top.isEmpty
          ? _EmptyNote(
              planned
                  ? 'No planned expenses this month.'
                  : 'No spending recorded this month.',
            )
          : Column(
              children: [
                for (var i = 0; i < top.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      border: i == top.length - 1
                          ? null
                          : Border(bottom: BorderSide(color: colors.border)),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 18,
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                top[i].$2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colors.textPrimary,
                                ),
                              ),
                              Text(
                                '${top[i].$3} · ${shortMonthDay(top[i].$1)}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isZeroAmount(top[i].$4) ? '—' : money(top[i].$4),
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
