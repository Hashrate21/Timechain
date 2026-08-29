import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money_format.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/projected_transaction.dart';
import '../providers/app_providers.dart';
import '../../domain/services/projection_service.dart';

/// Wide-layout rail for Projection screen.
/// Overdue / last paid / next unpaid — not limited to the projection range.
class ProjectionSummarySidePanel extends ConsumerWidget {
  const ProjectionSummarySidePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    String money(double v) => formatMoneyFromSettings(v, settings);

    final templatesAsync = ref.watch(projectedTransactionsProvider);
    final service = ref.watch(projectionServiceProvider);
    final paidIds =
        ref.watch(paidOccurrenceIdsProvider).valueOrNull ?? <String>{};
    final skippedIds =
        ref.watch(skippedOccurrenceIdsProvider).valueOrNull ?? <String>{};
    final categoryIsSavings = <String, bool>{
      for (final c in ref.watch(categoriesProvider).valueOrNull ?? [])
        c.id: c.isSavings,
    };

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // Far enough back for old unpaid; forward for upcoming
    final past = DateTime(now.year - 2, now.month, now.day);
    final future = DateTime(now.year + 1, now.month, now.day);

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 28, 24, 16),
      child: templatesAsync.when(
        data: (templates) {
          final expanded = service.expand(
            templates: templates,
            start: past,
            end: future,
          );

          final overdue = <ProjectionOccurrence>[];
          final paid = <ProjectionOccurrence>[];
          final unpaidUpcoming = <ProjectionOccurrence>[];

          for (final o in expanded) {
            if (skippedIds.contains(o.id)) continue;
            final d = DateTime(o.date.year, o.date.month, o.date.day);
            final isPaid = paidIds.contains(o.id);

            if (isPaid) {
              paid.add(o);
              continue;
            }
            // unpaid (not skipped)
            if (d.isBefore(today)) {
              overdue.add(o);
            } else {
              unpaidUpcoming.add(o);
            }
          }

          overdue.sort((a, b) => a.date.compareTo(b.date)); // oldest first
          paid.sort((a, b) => b.date.compareTo(a.date)); // most recent first
          unpaidUpcoming.sort((a, b) => a.date.compareTo(b.date));

          final last10Paid = paid.take(10).toList();
          final next10Unpaid = unpaidUpcoming.take(10).toList();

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
                    'Projection Summary',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.15,
                      color: colors.siderail,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Not limited to current range',
                    style: TextStyle(fontSize: 13, color: colors.textSecondary),
                  ),
                  if (overdue.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Overdue (${overdue.length})',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: colors.warningColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final o in overdue)
                      _row(
                        colors: colors,
                        money: money,
                        occ: o,
                        isSavings: categoryIsSavings[o.categoryId] == true,
                        emphasize: true,
                      ),
                  ],
                  const SizedBox(height: 14),
                  Divider(height: 1, color: colors.border),
                  const SizedBox(height: 14),
                  Text(
                    'Last 10 paid',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.15,
                      color: colors.siderail,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (last10Paid.isEmpty)
                    Text(
                      'None',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.textSecondary,
                      ),
                    )
                  else
                    for (final o in last10Paid)
                      _row(
                        colors: colors,
                        money: money,
                        occ: o,
                        isSavings: categoryIsSavings[o.categoryId] == true,
                        dim: true,
                      ),
                  const SizedBox(height: 14),
                  Divider(height: 1, color: colors.border),
                  const SizedBox(height: 14),
                  Text(
                    'Next 10 unpaid',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.15,
                      color: colors.siderail,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (next10Unpaid.isEmpty)
                    Text(
                      'None',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.textSecondary,
                      ),
                    )
                  else
                    for (final o in next10Unpaid)
                      _row(
                        colors: colors,
                        money: money,
                        occ: o,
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

  Widget _row({
    required AppColors colors,
    required String Function(double) money,
    required ProjectionOccurrence occ,
    bool isSavings = false,
    bool dim = false,
    bool emphasize = false,
  }) {
    final d =
        '${occ.date.month.toString().padLeft(2, '0')}/${occ.date.day.toString().padLeft(2, '0')}';
    final isIncome = occ.type == TransactionType.income;

    return Opacity(
      opacity: dim ? 0.60 : 1,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 40,
              child: Text(
                d,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: emphasize ? colors.warningColor : colors.textSecondary,
                ),
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      occ.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        decoration: dim ? TextDecoration.lineThrough : null,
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
                        color: colors.compliment3.withValues(alpha: 0.25),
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
                ],
              ),
            ),
            const SizedBox(width: 6),
            Text(
              isIncome ? '+${money(occ.amount)}' : money(-occ.amount),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isIncome ? colors.successColor : colors.dangerColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
