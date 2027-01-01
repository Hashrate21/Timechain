import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/category.dart';
import '../../domain/entities/projected_transaction.dart';
import '../../domain/services/projection_service.dart';

enum MonthPhase { past, current, future }

enum PlanStatus { paid, skipped, coming, overdue, neverPaid }

const monthShortNames = [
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

const weekdayShortNames = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

const weekdayFullNames = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

String shortMonthDay(DateTime d) => '${monthShortNames[d.month - 1]} ${d.day}';

bool isZeroAmount(double v) => v.abs() < 0.005;

MonthPhase monthPhaseFor(DateTime month, DateTime today) {
  final thisMonth = DateTime(today.year, today.month);
  final selected = DateTime(month.year, month.month);
  if (selected.isBefore(thisMonth)) return MonthPhase.past;
  if (selected.isAfter(thisMonth)) return MonthPhase.future;
  return MonthPhase.current;
}

class PlanItem {
  final ProjectionOccurrence occurrence;
  final PlanStatus status;
  final bool isSavings;

  const PlanItem(this.occurrence, this.status, this.isSavings);

  bool get isIncome => occurrence.type == TransactionType.income;
  bool get isExpense => !isIncome && !isSavings;
}

/// Computes the Paid / Skipped / Coming / Overdue / Never paid status for one
/// planned occurrence. Skipped takes precedence over Paid.
PlanStatus planStatusFor({
  required ProjectionOccurrence occurrence,
  required DateTime today,
  required Set<String> paidIds,
  required Set<String> skippedIds,
  MonthPhase? phaseOverride,
}) {
  if (skippedIds.contains(occurrence.id)) return PlanStatus.skipped;
  if (paidIds.contains(occurrence.id)) return PlanStatus.paid;
  final phase =
      phaseOverride ??
      monthPhaseFor(
        DateTime(occurrence.date.year, occurrence.date.month),
        today,
      );
  if (phase == MonthPhase.past) return PlanStatus.neverPaid;
  final occDay = DateTime(
    occurrence.date.year,
    occurrence.date.month,
    occurrence.date.day,
  );
  if (phase == MonthPhase.current && occDay.isBefore(today)) {
    return PlanStatus.overdue;
  }
  return PlanStatus.coming;
}

/// Expands projected templates between [start] and [end] (inclusive), skipping
/// transfers and attaching Paid/Skipped/Coming/Overdue/Never paid statuses.
List<PlanItem> expandPlanItems({
  required List<ProjectedTransaction> templates,
  required DateTime start,
  required DateTime end,
  required DateTime today,
  required Map<String, Category> categoryById,
  required Set<String> paidIds,
  required Set<String> skippedIds,
  required ProjectionService service,
  MonthPhase? phaseOverride,
}) {
  final occurrences = service.expand(
    templates: templates,
    start: start,
    end: end,
  );
  final items = <PlanItem>[];
  for (final o in occurrences) {
    if (o.type == TransactionType.transfer) continue;
    final cat = categoryById[o.categoryId];
    if (cat != null && cat.isTransfer) continue;
    final status = planStatusFor(
      occurrence: o,
      today: today,
      paidIds: paidIds,
      skippedIds: skippedIds,
      phaseOverride: phaseOverride,
    );
    items.add(PlanItem(o, status, cat?.isSavings ?? false));
  }
  return items;
}

class PlanStatusPill extends StatelessWidget {
  final PlanStatus status;
  const PlanStatusPill(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final (label, color) = switch (status) {
      PlanStatus.paid => ('Paid', colors.successColor),
      PlanStatus.skipped => ('Skipped', colors.textSecondary),
      PlanStatus.coming => ('Coming', colors.textSecondary),
      PlanStatus.overdue => ('Overdue', colors.warningColor),
      PlanStatus.neverPaid => ('Never paid', colors.warningColor),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        style: TextStyle(fontSize: 11, color: color),
      ),
    );
  }
}

/// Keeps the status badge immediately after the item name on one line.
class NameWithStatus extends StatelessWidget {
  final String name;
  final TextStyle style;
  final PlanStatus status;

  const NameWithStatus({
    super.key,
    required this.name,
    required this.style,
    required this.status,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final gap = width < 40 ? width * 0.1 : 6.0;
        return Row(
          children: [
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            SizedBox(width: gap),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: (width - gap).clamp(0.0, double.infinity),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: PlanStatusPill(status),
              ),
            ),
          ],
        );
      },
    );
  }
}
