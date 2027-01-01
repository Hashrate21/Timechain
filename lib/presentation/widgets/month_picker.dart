import 'package:flutter/material.dart';

/// Formats a [DateTime] as 'YYYY-MM' (e.g. '2026-12').
String formatYearMonth(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}';

/// Shared prev/next month picker used below screen headers.
class MonthPicker extends StatelessWidget {
  final DateTime month;
  final ValueChanged<DateTime> onChanged;
  final bool canBack;
  final bool canForward;
  final String prevTooltip;
  final String nextTooltip;

  const MonthPicker({
    super.key,
    required this.month,
    required this.onChanged,
    this.canBack = true,
    this.canForward = true,
    this.prevTooltip = 'Previous month',
    this.nextTooltip = 'Next month',
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: prevTooltip,
          onPressed: canBack
              ? () => onChanged(DateTime(month.year, month.month - 1))
              : null,
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        SizedBox(
          width: 72,
          child: Text(
            formatYearMonth(month),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
        IconButton(
          tooltip: nextTooltip,
          onPressed: canForward
              ? () => onChanged(DateTime(month.year, month.month + 1))
              : null,
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }
}
