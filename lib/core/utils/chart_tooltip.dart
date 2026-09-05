import 'package:flutter/material.dart';

class ChartTooltipStyle {
  static const double radius = 8;
  static const double borderWidth = 1;
  static const double fontSize = 13;

  static BoxDecoration box({required Color fill, required Color border}) {
    return BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: border, width: borderWidth),
    );
  }

  static TextStyle text(Color color) {
    return TextStyle(
      color: color,
      fontWeight: FontWeight.w700,
      fontSize: fontSize,
      height: 1.35,
    );
  }
}

/// Material Tooltip body: title + label/value table.
class ChartTooltipBody extends StatelessWidget {
  final String? title;
  final List<(String, String)> rows;
  final Color fill;
  final Color accent;

  const ChartTooltipBody({
    super.key,
    this.title,
    required this.rows,
    required this.fill,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: ChartTooltipStyle.box(fill: fill, border: accent),
      child: DefaultTextStyle(
        style: ChartTooltipStyle.text(accent),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null) ...[Text(title!), const SizedBox(height: 4)],
            Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                for (final row in rows)
                  TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(
                          right: 16,
                          top: 1,
                          bottom: 1,
                        ),
                        child: Text(row.$1),
                      ),
                      Text(row.$2, textAlign: TextAlign.right),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
