import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money_format.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/projected_transaction.dart';
import '../providers/app_providers.dart';
import '../session_view_state.dart';

enum _RailFilter { all, income, expense, savings }

class ProjectedSeriesSidePanel extends ConsumerStatefulWidget {
  const ProjectedSeriesSidePanel({super.key});

  @override
  ConsumerState<ProjectedSeriesSidePanel> createState() =>
      _ProjectedSeriesSidePanelState();
}

class _ProjectedSeriesSidePanelState
    extends ConsumerState<ProjectedSeriesSidePanel> {
  _RailFilter _filter = _RailFilter.values[SessionViewState.planRailFilter];

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    String money(double v) => formatMoneyFromSettings(v, settings);
    final service = ref.watch(projectionServiceProvider);

    final templatesAsync = ref.watch(projectedTransactionsProvider);
    final paidIds =
        ref.watch(paidOccurrenceIdsProvider).valueOrNull ?? <String>{};
    final skippedIds =
        ref.watch(skippedOccurrenceIdsProvider).valueOrNull ?? <String>{};
    final showCostNature = settings.showCostNature;
    final categoryIsSavings = <String, bool>{
      for (final c in ref.watch(categoriesProvider).valueOrNull ?? [])
        c.id: c.isSavings,
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 28, 24, 16),
      child: templatesAsync.when(
        data: (allTemplates) {
          final incomes =
              allTemplates
                  .where((t) => t.type == TransactionType.income)
                  .toList()
                ..sort(
                  (a, b) =>
                      a.name.toLowerCase().compareTo(b.name.toLowerCase()),
                );
          final living =
              allTemplates
                  .where(
                    (t) =>
                        t.type == TransactionType.expense &&
                        categoryIsSavings[t.categoryId] != true,
                  )
                  .toList()
                ..sort(
                  (a, b) =>
                      a.name.toLowerCase().compareTo(b.name.toLowerCase()),
                );
          final savings =
              allTemplates
                  .where((t) => categoryIsSavings[t.categoryId] == true)
                  .toList()
                ..sort(
                  (a, b) =>
                      a.name.toLowerCase().compareTo(b.name.toLowerCase()),
                );

          final showIncome =
              _filter == _RailFilter.all || _filter == _RailFilter.income;
          final showExpense =
              _filter == _RailFilter.all || _filter == _RailFilter.expense;
          final showSavings =
              _filter == _RailFilter.all || _filter == _RailFilter.savings;

          final series = <ProjectedTransaction>[
            if (showIncome) ...incomes,
            if (showExpense) ...living,
            if (showSavings) ...savings,
          ];

          final fixed = series
              .where(
                (t) =>
                    t.costNature == CostNature.fixed &&
                    categoryIsSavings[t.categoryId] != true &&
                    t.type != TransactionType.income,
              )
              .toList();
          final variable = series
              .where(
                (t) =>
                    t.costNature == CostNature.variable &&
                    categoryIsSavings[t.categoryId] != true &&
                    t.type != TransactionType.income,
              )
              .toList();

          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final farEnd = DateTime(now.year, now.month + 12, now.day);

          final expanded = service.expand(
            templates: series,
            start: today,
            end: farEnd,
          );

          final upcoming =
              expanded.where((o) => !skippedIds.contains(o.id)).toList()
                ..sort((a, b) => a.date.compareTo(b.date));

          final next10 = upcoming.take(10).toList();

          return Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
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
                    'Plan',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.15,
                      color: colors.siderail,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _chip('All', _RailFilter.all, colors),
                      _chip('Income', _RailFilter.income, colors),
                      _chip('Expense', _RailFilter.expense, colors),
                      _chip('Savings', _RailFilter.savings, colors),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Series',
                    style: TextStyle(
                      fontSize: 14,
                      color: colors.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (showIncome && incomes.isNotEmpty) ...[
                    Text(
                      'Income',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final t in incomes)
                      _seriesChip(
                        colors: colors,
                        money: money,
                        name: t.name,
                        amount: t.amount,
                        showNature: false,
                        isFixed: true,
                        isIncome: true,
                        isSavings: false,
                      ),
                    const SizedBox(height: 12),
                  ],
                  if (showExpense && (fixed.isNotEmpty || variable.isNotEmpty))
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _seriesColumn(
                            colors: colors,
                            money: money,
                            label: 'Fixed',
                            items: fixed,
                            showNature: showCostNature,
                            isFixedColumn: true,
                            isIncome: false,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _seriesColumn(
                            colors: colors,
                            money: money,
                            label: 'Variable',
                            items: variable,
                            showNature: showCostNature,
                            isFixedColumn: false,
                            isIncome: false,
                          ),
                        ),
                      ],
                    ),
                  if (showSavings && savings.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Savings',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final t in savings)
                      _seriesChip(
                        colors: colors,
                        money: money,
                        name: t.name,
                        amount: t.amount,
                        showNature: true,
                        isFixed: false,
                        isIncome: false,
                        isSavings: true,
                      ),
                  ],
                  const SizedBox(height: 16),
                  Divider(height: 2, color: colors.border),
                  const SizedBox(height: 14),
                  Text(
                    'Next 10',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.15,
                      color: colors.siderail,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (next10.isEmpty)
                    Text(
                      'None upcoming',
                      style: TextStyle(
                        fontSize: 14,
                        color: colors.textSecondary,
                      ),
                    )
                  else
                    for (final o in next10)
                      _occChip(
                        colors: colors,
                        money: money,
                        name: o.name,
                        amount: o.amount,
                        date: o.date,
                        isIncome: o.type == TransactionType.income,
                        isPaid: paidIds.contains(o.id),
                        isSavings: categoryIsSavings[o.categoryId] == true,
                      ),
                ],
              ),
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
      ),
    );
  }

  Widget _chip(String label, _RailFilter value, AppColors colors) {
    final selected = _filter == value;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() {
        _filter = value;
        SessionViewState.planRailFilter = value.index;
      }),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      backgroundColor: colors.surfaceElevated,
      selectedColor: colors.primary.withValues(alpha: 0.2),
      checkmarkColor: colors.primary,
      side: BorderSide(color: selected ? colors.primary : colors.border),
      labelStyle: TextStyle(
        fontSize: 11,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }

  Widget _seriesColumn({
    required AppColors colors,
    required String Function(double) money,
    required String label,
    required List<ProjectedTransaction> items,
    required bool showNature,
    required bool isFixedColumn,
    required bool isIncome,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        if (items.isEmpty)
          Text('—', style: TextStyle(fontSize: 13, color: colors.textSecondary))
        else
          for (final t in items)
            _seriesChip(
              colors: colors,
              money: money,
              name: t.name,
              amount: t.amount,
              showNature: showNature,
              isFixed: isFixedColumn,
              isIncome: isIncome,
              isSavings: false,
            ),
      ],
    );
  }

  Widget _seriesChip({
    required AppColors colors,
    required String Function(double) money,
    required String name,
    required double amount,
    required bool showNature,
    required bool isFixed,
    required bool isIncome,
    required bool isSavings,
  }) {
    final badgeBg = isSavings
        ? colors.compliment3.withValues(alpha: 0.15)
        : isFixed
        ? colors.compliment1.withValues(alpha: 0.1)
        : colors.compliment2.withValues(alpha: 0.1);
    final badgeFg = isSavings
        ? colors.compliment3
        : isFixed
        ? colors.compliment1
        : colors.compliment2;
    final badgeLetter = isSavings ? 'S' : (isFixed ? 'F' : 'V');

    final nameStyle = const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
    );
    final amountStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: isIncome ? colors.successColor : colors.primary,
    );
    final amountText = money(amount);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.railborder.withValues(alpha: 1)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const badgeSlot = 26.0;
          final badgeW = showNature ? badgeSlot : 0.0;
          const gap = 8.0;

          final nameTp = TextPainter(
            text: TextSpan(text: name, style: nameStyle),
            maxLines: 1,
            textDirection: TextDirection.ltr,
          )..layout();

          final amountTp = TextPainter(
            text: TextSpan(text: amountText, style: amountStyle),
            maxLines: 1,
            textDirection: TextDirection.ltr,
          )..layout();

          final fitsOneLine =
              badgeW + nameTp.width + gap + amountTp.width <=
              constraints.maxWidth;

          final badge = showNature
              ? Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: badgeBg,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    badgeLetter,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: badgeFg,
                    ),
                  ),
                )
              : null;

          if (fitsOneLine) {
            return Row(
              children: [
                if (badge != null) ...[badge, const SizedBox(width: 6)],
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: nameStyle,
                  ),
                ),
                const SizedBox(width: gap),
                Text(amountText, style: amountStyle),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (badge != null) ...[badge, const SizedBox(width: 6)],
                  Expanded(child: Text(name, style: nameStyle)),
                ],
              ),
              const SizedBox(height: 2),
              Text(amountText, style: amountStyle),
            ],
          );
        },
      ),
    );
  }

  Widget _occChip({
    required AppColors colors,
    required String Function(double) money,
    required String name,
    required double amount,
    required DateTime date,
    required bool isIncome,
    required bool isPaid,
    required bool isSavings,
  }) {
    final d =
        '${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';

    return Opacity(
      opacity: isPaid ? 0.55 : 1,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: colors.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.railborder),
        ),
        child: Row(
          children: [
            Text(
              d,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (isSavings) ...[
              const SizedBox(width: 6),
              Container(
                width: 16,
                height: 16,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.compliment3.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  'S',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: colors.compliment3,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 8),
            Text(
              money(amount),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isIncome ? colors.successColor : colors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
