import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money_format.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/projected_transaction.dart';
import '../providers/app_providers.dart';

class ProjectedSeriesSidePanel extends ConsumerWidget {
  final TransactionType type;

  const ProjectedSeriesSidePanel({super.key, required this.type});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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

    final isIncome = type == TransactionType.income;
    final title = isIncome ? 'Incomes' : 'Expenses';

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 28, 24, 16),
      child: templatesAsync.when(
        data: (allTemplates) {
          final templates = allTemplates.where((t) => t.type == type).toList()
            ..sort(
              (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            );

          final fixed = templates
              .where((t) => t.costNature == CostNature.fixed)
              .toList();
          final variable = templates
              .where((t) => t.costNature == CostNature.variable)
              .toList();

          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final farEnd = DateTime(now.year, now.month + 12, now.day);

          final expanded = service.expand(
            templates: templates,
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
                    title,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.15,
                      color: colors.siderail,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Series',
                    style: TextStyle(
                      fontSize: 14,
                      color: colors.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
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
                          isIncome: isIncome,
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
                          isIncome: isIncome,
                        ),
                      ),
                    ],
                  ),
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
                        isIncome: isIncome,
                        isPaid: paidIds.contains(o.id),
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
  }) {
    final badgeBg = isFixed
        ? colors.compliment1.withValues(alpha: 0.1)
        : colors.compliment2.withValues(alpha: 0.1);
    final badgeFg = isFixed ? colors.compliment1 : colors.compliment2;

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
          const badgeSlot = 26.0; // 20 + gap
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
                    isFixed ? 'F' : 'V',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: badgeFg,
                    ),
                  ),
                )
              : null;

          if (fitsOneLine) {
            // Car Insurance                $97.93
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

          // Car Insurance
          // $97.93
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
