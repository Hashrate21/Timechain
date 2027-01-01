import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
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

DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Returns the Sunday on or before [d].
DateTime _sundayOnOrBefore(DateTime d) {
  final offset = d.weekday % 7; // Sunday = 7 -> 0, Monday = 1 -> 1, ..., Sat = 6
  return DateTime(d.year, d.month, d.day - offset);
}

/// Returns the Saturday on or after [d].
DateTime _saturdayOnOrAfter(DateTime d) {
  final offset = 6 - (d.weekday % 7);
  return DateTime(d.year, d.month, d.day + offset);
}

String _fullDateLabel(DateTime d) {
  final weekday = weekdayFullNames[d.weekday % 7];
  return '$weekday, ${monthShortNames[d.month - 1]} ${d.day}, ${d.year}';
}

String _dayHeaderLabel(DateTime d) {
  final weekday = weekdayShortNames[d.weekday % 7];
  return '$weekday, ${monthShortNames[d.month - 1]} ${d.day}';
}

String _signedMoney(double v, AppSettings settings) {
  final formatted = formatMoneyFromSettings(v.abs(), settings);
  if (v > 0) return '+$formatted';
  if (v < 0) return '-$formatted';
  return '—';
}

class _CalendarEntry {
  final DateTime date;
  final String name;
  final double amount;
  final bool isIncome;
  final bool isSavings;
  final String categoryId;
  final PlanItem? plan;
  final ActualTransaction? actual;

  const _CalendarEntry._({
    required this.date,
    required this.name,
    required this.amount,
    required this.isIncome,
    required this.isSavings,
    required this.categoryId,
    this.plan,
    this.actual,
  });

  factory _CalendarEntry.fromPlan(PlanItem p) => _CalendarEntry._(
    date: _dayOnly(p.occurrence.date),
    name: p.occurrence.name,
    amount: p.occurrence.amount,
    isIncome: p.isIncome,
    isSavings: p.isSavings,
    categoryId: p.occurrence.categoryId,
    plan: p,
  );

  factory _CalendarEntry.fromActual(ActualTransaction t, bool isSavings) =>
      _CalendarEntry._(
        date: _dayOnly(t.date),
        name: t.name,
        amount: t.amount,
        isIncome: t.type == TransactionType.income,
        isSavings: isSavings,
        categoryId: t.categoryId,
        actual: t,
      );

  bool get isPlanned => plan != null;
  bool get isSkipped => plan?.status == PlanStatus.skipped;
  bool get isPaid => plan?.status == PlanStatus.paid;
  bool get isOverdue =>
      plan?.status == PlanStatus.overdue ||
      plan?.status == PlanStatus.neverPaid;
}

class _DayBucket {
  final DateTime date;
  final List<_CalendarEntry> planned;
  final List<_CalendarEntry> actuals;

  const _DayBucket({
    required this.date,
    required this.planned,
    required this.actuals,
  });

  /// Combined lists hide paid planned items; the day panel keeps the originals.
  List<_CalendarEntry> visible(AppMode mode) {
    if (mode == AppMode.combined) {
      return [...planned.where((e) => !e.isPaid), ...actuals];
    }
    return [...planned, ...actuals];
  }

  bool isVisibleEmpty(AppMode mode) {
    if (mode == AppMode.combined) {
      return actuals.isEmpty && planned.every((e) => e.isPaid);
    }
    return isEmpty;
  }

  bool get isEmpty => planned.isEmpty && actuals.isEmpty;

  /// Actual transactions count on their own day. Planned occurrences count
  /// only from today onward, and only while neither Paid nor Skipped.
  ({double income, double expenses, double net}) totals(
    AppMode mode,
    DateTime today,
  ) {
    final localToday = DateTime(today.year, today.month, today.day);
    final source = <_CalendarEntry>[
      if (mode != AppMode.projection) ...actuals,
      if (mode != AppMode.actuals)
        ...planned.where(
          (e) =>
              !_dayOnly(e.date).isBefore(localToday) &&
              !e.isPaid &&
              !e.isSkipped,
        ),
    ];

    double inc = 0;
    double exp = 0;
    for (final e in source) {
      if (e.isIncome) {
        inc += e.amount;
      } else {
        exp += e.amount;
      }
    }
    return (income: inc, expenses: exp, net: inc - exp);
  }
}

class _CalendarData {
  final DateTime month;
  final DateTime today;
  final AppMode mode;
  final DateTime gridStart;
  final DateTime gridEnd;
  final List<DateTime> gridDays;
  final Map<DateTime, _DayBucket> byDay;
  final Map<String, Category> categoryById;

  const _CalendarData({
    required this.month,
    required this.today,
    required this.mode,
    required this.gridStart,
    required this.gridEnd,
    required this.gridDays,
    required this.byDay,
    required this.categoryById,
  });

  _DayBucket bucketFor(DateTime d) {
    final key = _dayOnly(d);
    return byDay[key] ??
        _DayBucket(date: key, planned: const [], actuals: const []);
  }

  static _CalendarData build({
    required DateTime month,
    required DateTime today,
    required AppMode mode,
    required List<Category> categories,
    required List<ActualTransaction> transactions,
    required List<ProjectedTransaction> templates,
    required Set<String> paidIds,
    required Set<String> skippedIds,
    required ProjectionService service,
  }) {
    final categoryById = {for (final c in categories) c.id: c};
    final monthStart = DateTime(month.year, month.month, 1);
    final monthEnd = DateTime(month.year, month.month + 1, 0);
    final gridStart = _sundayOnOrBefore(monthStart);
    final gridEnd = _saturdayOnOrAfter(monthEnd);

    final gridDays = <DateTime>[];
    for (
      var d = gridStart;
      !d.isAfter(gridEnd);
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      gridDays.add(d);
    }

    final plannedMap = <DateTime, List<_CalendarEntry>>{};
    final actualMap = <DateTime, List<_CalendarEntry>>{};

    if (mode != AppMode.actuals) {
      final planItems = expandPlanItems(
        templates: templates,
        start: gridStart,
        end: gridEnd,
        today: today,
        categoryById: categoryById,
        paidIds: paidIds,
        skippedIds: skippedIds,
        service: service,
      );
      for (final p in planItems) {
        final day = _dayOnly(p.occurrence.date);
        plannedMap.putIfAbsent(day, () => []).add(_CalendarEntry.fromPlan(p));
      }
    }

    if (mode != AppMode.projection) {
      for (final t in transactions) {
        if (t.type == TransactionType.transfer) continue;
        final cat = categoryById[t.categoryId];
        if (cat != null && cat.isTransfer) continue;
        final day = _dayOnly(t.date);
        if (day.isBefore(gridStart) || day.isAfter(gridEnd)) continue;
        actualMap
            .putIfAbsent(day, () => [])
            .add(_CalendarEntry.fromActual(t, cat?.isSavings ?? false));
      }
    }

    final byDay = <DateTime, _DayBucket>{};
    for (final d in gridDays) {
      final p = plannedMap[d] ?? const <_CalendarEntry>[];
      final a = actualMap[d] ?? const <_CalendarEntry>[];
      if (p.isNotEmpty || a.isNotEmpty) {
        byDay[d] = _DayBucket(date: d, planned: p, actuals: a);
      }
    }

    return _CalendarData(
      month: DateTime(month.year, month.month),
      today: today,
      mode: mode,
      gridStart: gridStart,
      gridEnd: gridEnd,
      gridDays: gridDays,
      byDay: byDay,
      categoryById: categoryById,
    );
  }
}

/// Calendar screen in Grid or Agenda view, available in every app mode.
class CalendarScreen extends ConsumerStatefulWidget {
  final bool agendaView;

  const CalendarScreen({super.key, required this.agendaView});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  final Map<DateTime, GlobalKey> _agendaDayKeys = {};
  final Map<DateTime, GlobalKey> _agendaWeekKeys = {};
  DateTime? _lastMonth;

  Set<String> _collapsedWeeks(DateTime month) =>
      SessionViewState.calendarCollapsedWeeks.putIfAbsent(
        formatYearMonth(month),
        () => <String>{},
      );

  void _toggleWeek(DateTime weekStart) {
    final month = _lastMonth ?? weekStart;
    final collapsed = _collapsedWeeks(month);
    final key = _weekId(weekStart);
    setState(() {
      if (!collapsed.remove(key)) collapsed.add(key);
    });
  }

  DateTime? _resolveSelectedDay(DateTime month, DateTime today) {
    final normalizedMonth = DateTime(month.year, month.month);
    if (_lastMonth != normalizedMonth) {
      _lastMonth = normalizedMonth;
      final saved = SessionViewState.calendarSelectedDay;
      if (SessionViewState.calendarHasSelection) {
        if (saved != null &&
            saved.year == normalizedMonth.year &&
            saved.month == normalizedMonth.month) {
          return saved;
        }
        // Month changed: default to today if today is in this month, else none.
        final fallback =
            (today.year == normalizedMonth.year &&
                today.month == normalizedMonth.month)
            ? today
            : null;
        SessionViewState.calendarSelectedDay = fallback;
        return fallback;
      }
      final initial =
          (today.year == normalizedMonth.year &&
              today.month == normalizedMonth.month)
          ? today
          : null;
      SessionViewState.calendarSelectedDay = initial;
      SessionViewState.calendarHasSelection = true;
      return initial;
    }
    return SessionViewState.calendarSelectedDay;
  }

  void _selectDay(DateTime? day, {bool scrollInAgenda = false}) {
    final normalized = day == null ? null : _dayOnly(day);
    setState(() {
      SessionViewState.calendarSelectedDay = normalized;
      SessionViewState.calendarHasSelection = true;
      if (normalized != null && _lastMonth != null) {
        _collapsedWeeks(_lastMonth!).remove(
          _weekId(_sundayOnOrBefore(normalized)),
        );
      }
    });
    if (scrollInAgenda && normalized != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        var ctx = _agendaDayKeys[normalized]?.currentContext;
        ctx ??= _agendaWeekKeys[_sundayOnOrBefore(normalized)]?.currentContext;
        if (ctx == null || !ctx.mounted) return;
        // Scroll only the agenda list, never any surrounding page.
        final scrollable = Scrollable.maybeOf(ctx);
        final object = ctx.findRenderObject();
        if (scrollable != null && object != null) {
          scrollable.position.ensureVisible(
            object,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            alignment: 0.1,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final month = ref.watch(focusMonthProvider);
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
    final paidIds = showPlanData
        ? ref.watch(paidOccurrenceIdsProvider).valueOrNull ?? <String>{}
        : <String>{};
    final skippedIds = showPlanData
        ? ref.watch(skippedOccurrenceIdsProvider).valueOrNull ?? <String>{}
        : <String>{};
    final service = ref.watch(projectionServiceProvider);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final phase = monthPhaseFor(month, today);
    final selectedDay = _resolveSelectedDay(month, today);

    final picker = Padding(
      padding: const EdgeInsets.fromLTRB(32, 8, 32, 12),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          MonthPicker(month: month, onChanged: (m) => setFocusMonth(ref, m)),
          Text(
            switch (phase) {
              MonthPhase.past => 'Past month',
              MonthPhase.current => 'This month',
              MonthPhase.future => 'Future month',
            },
            style: TextStyle(fontSize: 13, color: colors.textSecondary),
          ),
        ],
      ),
    );

    final categories = categoriesAsync.valueOrNull;
    final transactions = transactionsAsync.valueOrNull;
    final templates = templatesAsync.valueOrNull;
    if (categories == null || transactions == null || templates == null) {
      final error =
          categoriesAsync.error ??
          transactionsAsync.error ??
          templatesAsync.error;
      return Column(
        children: [
          picker,
          Expanded(
            child: Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : Text('Error: $error'),
            ),
          ),
        ],
      );
    }

    final data = _CalendarData.build(
      month: month,
      today: today,
      mode: mode,
      categories: categories,
      transactions: transactions,
      templates: templates,
      paidIds: paidIds,
      skippedIds: skippedIds,
      service: service,
    );

    return Column(
      children: [
        picker,
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 960;
                final selected = selectedDay;
                final Widget? dayPanel = selected == null
                    ? null
                    : _DayDetailPanel(
                        day: selected,
                        bucket: data.bucketFor(selected),
                        data: data,
                        settings: settings,
                        onClose: () => _selectDay(null),
                      );
                final monthId = formatYearMonth(data.month);
                final Widget? panelScroll = dayPanel == null
                    ? null
                    : SingleChildScrollView(
                        key: ValueKey(
                          'calendar-day-panel-${_weekId(selected!)}',
                        ),
                        primary: false,
                        child: dayPanel,
                      );

                Widget listScroll(Widget child, String name) =>
                    SingleChildScrollView(
                      key: ValueKey('calendar-$name-scroll'),
                      primary: false,
                      child: child,
                    );

                Widget narrowLayout(Widget content) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (panelScroll != null) ...[
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: constraints.maxHeight * 0.42,
                        ),
                        child: panelScroll,
                      ),
                      const SizedBox(height: 12),
                    ],
                    Expanded(child: content),
                  ],
                );

                final Widget left;
                final Widget right;
                if (widget.agendaView) {
                  final miniGrid = _MiniMonthCard(
                    data: data,
                    selectedDay: selectedDay,
                    onSelectDay: (d) => _selectDay(d, scrollInAgenda: true),
                  );
                  final agenda = _AgendaView(
                    data: data,
                    settings: settings,
                    selectedDay: selectedDay,
                    dayKeys: _agendaDayKeys,
                    weekKeys: _agendaWeekKeys,
                    collapsedWeeks: _collapsedWeeks(data.month),
                    onToggleWeek: _toggleWeek,
                    onSelectDay: (d) => _selectDay(d),
                  );

                  if (!wide) {
                    return narrowLayout(
                      listScroll(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            miniGrid,
                            const SizedBox(height: 12),
                            agenda,
                          ],
                        ),
                        'agenda-$monthId',
                      ),
                    );
                  }
                  left = listScroll(agenda, 'agenda-$monthId');
                  right = SizedBox(
                    width: 340,
                    child: LayoutBuilder(
                      builder: (context, sideConstraints) {
                        // Keep the mini month and day panel independently
                        // visible. Only an unusually short window requires
                        // scrolling the mini month itself.
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: panelScroll == null
                                    ? sideConstraints.maxHeight
                                    : (sideConstraints.maxHeight - 16)
                                            .clamp(0.0, double.infinity) *
                                        0.65,
                              ),
                              child: SingleChildScrollView(
                                primary: false,
                                child: miniGrid,
                              ),
                            ),
                            if (panelScroll != null) ...[
                              const SizedBox(height: 16),
                              Flexible(child: panelScroll),
                            ],
                          ],
                        );
                    },
                    ),
                  );
                } else {
                  left = listScroll(
                    _MonthGridCard(
                      data: data,
                      settings: settings,
                      selectedDay: selectedDay,
                      onSelectDay: (d) => _selectDay(d),
                    ),
                    'grid-$monthId',
                  );
                  if (panelScroll == null) return left;
                  if (!wide) return narrowLayout(left);
                  right = SizedBox(
                    width: 340,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [Flexible(child: panelScroll)],
                    ),
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: left),
                    const SizedBox(width: 16),
                    right,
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

// ---------------------------------------------------------------------------
// Grid view
// ---------------------------------------------------------------------------

class _MonthGridCard extends StatelessWidget {
  final _CalendarData data;
  final AppSettings settings;
  final DateTime? selectedDay;
  final ValueChanged<DateTime> onSelectDay;

  const _MonthGridCard({
    required this.data,
    required this.settings,
    required this.selectedDay,
    required this.onSelectDay,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final weeks = <List<DateTime>>[];
    for (var i = 0; i < data.gridDays.length; i += 7) {
      weeks.add(data.gridDays.sublist(i, i + 7));
    }

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cellWidth = constraints.maxWidth / 7;
          final cellHeight = cellWidth < 76 ? 76.0 : 122.0;
          return Column(
            children: [
              // Sunday–Saturday header row
              Container(
                decoration: BoxDecoration(
                  color: colors.surfaceElevated,
                  border: Border(bottom: BorderSide(color: colors.border)),
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < 7; i++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              weekdayShortNames[i],
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: (i == 0 || i == 6)
                                    ? colors.textSecondary
                                    : colors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              for (var w = 0; w < weeks.length; w++)
                Row(
                  children: [
                    for (var d = 0; d < 7; d++)
                      Expanded(
                        child: _GridDayCell(
                          date: weeks[w][d],
                          bucket: data.bucketFor(weeks[w][d]),
                          data: data,
                          settings: settings,
                          cellWidth: cellWidth,
                          cellHeight: cellHeight,
                          isSelected:
                              selectedDay != null &&
                              _sameDay(weeks[w][d], selectedDay!),
                          isLastRow: w == weeks.length - 1,
                          isLastCol: d == 6,
                          onTap: () => onSelectDay(weeks[w][d]),
                        ),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

class _GridDayCell extends StatelessWidget {
  final DateTime date;
  final _DayBucket bucket;
  final _CalendarData data;
  final AppSettings settings;
  final double cellWidth;
  final double cellHeight;
  final bool isSelected;
  final bool isLastRow;
  final bool isLastCol;
  final VoidCallback onTap;

  const _GridDayCell({
    required this.date,
    required this.bucket,
    required this.data,
    required this.settings,
    required this.cellWidth,
    required this.cellHeight,
    required this.isSelected,
    required this.isLastRow,
    required this.isLastCol,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isOutside =
        date.month != data.month.month || date.year != data.month.year;
    final isToday = _sameDay(date, data.today);
    final isWeekend =
        date.weekday == DateTime.sunday || date.weekday == DateTime.saturday;
    final totals = bucket.totals(data.mode, data.today);
    final items = bucket.visible(data.mode);

    Color bg = Colors.transparent;
    if (isSelected) {
      bg = colors.primary.withValues(alpha: 0.12);
    } else if (isOutside) {
      bg = colors.background.withValues(alpha: 0.45);
    } else if (isWeekend) {
      bg = colors.background.withValues(alpha: 0.22);
    }

    final int maxChips = cellWidth >= 115
        ? 3
        : cellWidth >= 76
        ? 2
        : 0;
    final showAmountInChip = cellWidth >= 115;

    return InkWell(
      onTap: onTap,
      child: Container(
        height: cellHeight,
        decoration: BoxDecoration(
          color: bg,
          border: Border(
            right: isLastCol
                ? BorderSide.none
                : BorderSide(color: colors.border),
            bottom: isLastRow
                ? BorderSide.none
                : BorderSide(color: colors.border),
          ),
        ),
        child: Container(
          decoration: isToday
              ? BoxDecoration(
                  border: Border.all(color: colors.primary, width: 1.6),
                )
              : isSelected
              ? BoxDecoration(
                  border: Border.all(
                    color: colors.primary.withValues(alpha: 0.55),
                    width: 1.2,
                  ),
                )
              : null,
          padding: EdgeInsets.all(cellWidth < 76 ? 4 : 6),
          child: Opacity(
            opacity: isOutside ? 0.5 : 1.0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top row: day number + optional net
                Row(
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${date.day}',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isToday || isSelected
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: isToday
                                ? colors.primary
                                : isOutside
                                ? colors.textSecondary
                                : colors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    if (!isZeroAmount(totals.net) && cellWidth >= 76) ...[
                      const SizedBox(width: 4),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            _signedMoney(totals.net, settings),
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: totals.net > 0
                                  ? colors.successColor
                                  : colors.dangerColor,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                if (items.isNotEmpty)
                  Expanded(
                    child: maxChips == 0
                        ? Align(
                            alignment: Alignment.topLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                items.length == 1
                                    ? '1 item'
                                    : '${items.length} items',
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: items.any((e) => e.isOverdue)
                                      ? colors.warningColor
                                      : colors.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (
                                var i = 0;
                                i < items.length && i < maxChips;
                                i++
                              ) ...[
                                if (i > 0) const SizedBox(height: 3),
                                _GridItemChip(
                                  entry: items[i],
                                  category:
                                      data.categoryById[items[i].categoryId],
                                  settings: settings,
                                  showAmount: showAmountInChip,
                                ),
                              ],
                              if (items.length > maxChips) ...[
                                const SizedBox(height: 2),
                                Text(
                                  '+${items.length - maxChips} more',
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: colors.textSecondary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GridItemChip extends StatelessWidget {
  final _CalendarEntry entry;
  final Category? category;
  final AppSettings settings;
  final bool showAmount;

  const _GridItemChip({
    required this.entry,
    required this.category,
    required this.settings,
    required this.showAmount,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final dotColor = CategoryColor.parse(
      category?.color ?? '',
      fallback: colors.primary,
    ).start;
    final skipped = entry.isSkipped;
    final overdue = entry.isOverdue;

    final Color bg = overdue
        ? colors.warningColor.withValues(alpha: 0.14)
        : colors.surfaceElevated;
    final Color borderColor = overdue
        ? colors.warningColor.withValues(alpha: 0.45)
        : colors.border;

    return Opacity(
      opacity: skipped ? 0.55 : 1.0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: borderColor, width: 0.8),
        ),
        child: Row(
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: skipped ? colors.textSecondary : dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            if (entry.isPaid) ...[
              Icon(Icons.check_rounded, size: 11, color: colors.successColor),
              const SizedBox(width: 2),
            ],
            Expanded(
              child: Text(
                entry.name,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  color: overdue
                      ? colors.warningColor
                      : skipped
                      ? colors.textSecondary
                      : colors.textPrimary,
                  decoration: skipped ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
            if (showAmount && !isZeroAmount(entry.amount)) ...[
              const SizedBox(width: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 54),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    formatMoneyFromSettings(entry.amount, settings),
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: skipped
                          ? colors.textSecondary
                          : overdue
                          ? colors.warningColor
                          : entry.isIncome
                          ? colors.successColor
                          : colors.textSecondary,
                      decoration: skipped ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Agenda view + Mini month grid
// ---------------------------------------------------------------------------

String _weekId(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class _AgendaView extends StatelessWidget {
  final _CalendarData data;
  final AppSettings settings;
  final DateTime? selectedDay;
  final Map<DateTime, GlobalKey> dayKeys;
  final Map<DateTime, GlobalKey> weekKeys;
  final Set<String> collapsedWeeks;
  final ValueChanged<DateTime> onToggleWeek;
  final ValueChanged<DateTime> onSelectDay;

  const _AgendaView({
    required this.data,
    required this.settings,
    required this.selectedDay,
    required this.dayKeys,
    required this.weekKeys,
    required this.collapsedWeeks,
    required this.onToggleWeek,
    required this.onSelectDay,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final weeks = <List<DateTime>>[];
    for (var i = 0; i < data.gridDays.length; i += 7) {
      final week = data.gridDays.sublist(i, i + 7);
      // Only include days belonging to the focused month inside agenda groups.
      final inMonth = week
          .where(
            (d) => d.month == data.month.month && d.year == data.month.year,
          )
          .toList();
      if (inMonth.isNotEmpty) weeks.add(inMonth);
    }

    final hasAny = weeks.any(
      (w) => w.any(
        (d) =>
            !data.bucketFor(d).isVisibleEmpty(data.mode) ||
            !isZeroAmount(data.bucketFor(d).totals(data.mode, data.today).net),
      ),
    );

    if (!hasAny) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.border),
        ),
        child: Text(
          'Nothing scheduled or recorded this month.',
          style: TextStyle(fontSize: 13, color: colors.textSecondary),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var wIdx = 0; wIdx < weeks.length; wIdx++) ...[
          _buildWeekCard(context, weeks[wIdx]),
          if (wIdx < weeks.length - 1) const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _buildWeekCard(BuildContext context, List<DateTime> daysInWeek) {
    final colors = AppColors.of(context);
    final weekStart = _sundayOnOrBefore(daysInWeek.first);
    final weekEnd = _saturdayOnOrAfter(daysInWeek.last);
    final collapsed = collapsedWeeks.contains(_weekId(weekStart));
    final nonEmptyDays = daysInWeek
        .where((d) => !data.bucketFor(d).isVisibleEmpty(data.mode))
        .toList();

    // Totals use the original entries, including paid planned items hidden
    // from the Combined list.
    double weekNet = 0;
    for (final d in daysInWeek) {
      weekNet += data.bucketFor(d).totals(data.mode, data.today).net;
    }

    if (nonEmptyDays.isEmpty &&
        (data.mode != AppMode.combined || isZeroAmount(weekNet))) {
      return const SizedBox.shrink();
    }

    return Container(
      key: weekKeys.putIfAbsent(weekStart, () => GlobalKey()),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Week Sun–Sat header with week net
          Semantics(
            button: true,
            expanded: !collapsed,
            child: InkWell(
              onTap: () => onToggleWeek(weekStart),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceElevated,
                  border: collapsed
                      ? null
                      : Border(bottom: BorderSide(color: colors.border)),
                ),
                child: Row(
                  children: [
                      AnimatedRotation(
                        turns: collapsed ? 0 : 0.25,
                        duration: const Duration(milliseconds: 150),
                        child: Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${shortMonthDay(weekStart)} – ${shortMonthDay(weekEnd)}',
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      if (!isZeroAmount(weekNet))
                        Text(
                          _signedMoney(weekNet, settings),
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: weekNet > 0
                                ? colors.successColor
                                : colors.dangerColor,
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ),
          if (!collapsed)
            for (var i = 0; i < nonEmptyDays.length; i++)
              _buildDaySection(
                context,
                nonEmptyDays[i],
                isFirst: i == 0,
              ),
        ],
      ),
    );
  }

  Widget _buildDaySection(
    BuildContext context,
    DateTime day, {
    required bool isFirst,
  }) {
    final colors = AppColors.of(context);
    final bucket = data.bucketFor(day);
    final isSelected = selectedDay != null && _sameDay(day, selectedDay!);
    final isToday = _sameDay(day, data.today);
    final key = dayKeys.putIfAbsent(_dayOnly(day), () => GlobalKey());
    final items = bucket.visible(data.mode);
    final dayTotals = bucket.totals(data.mode, data.today);

    return Container(
      key: key,
      decoration: BoxDecoration(
        color: isSelected
            ? colors.primary.withValues(alpha: 0.08)
            : Colors.transparent,
        border: isFirst
            ? null
            : Border(top: BorderSide(color: colors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => onSelectDay(day),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      isToday
                          ? '${_dayHeaderLabel(day)} · Today'
                          : _dayHeaderLabel(day),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isToday || isSelected
                            ? colors.primary
                            : colors.textSecondary,
                      ),
                    ),
                  ),
                  if (!isZeroAmount(dayTotals.net))
                    Text(
                      _signedMoney(dayTotals.net, settings),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: dayTotals.net > 0
                            ? colors.successColor
                            : colors.dangerColor,
                      ),
                    ),
                ],
              ),
            ),
          ),
          for (var j = 0; j < items.length; j++)
            _AgendaRow(
              entry: items[j],
              category: data.categoryById[items[j].categoryId],
              settings: settings,
              onTap: () => onSelectDay(day),
            ),
        ],
      ),
    );
  }
}

class _AgendaRow extends StatelessWidget {
  final _CalendarEntry entry;
  final Category? category;
  final AppSettings settings;
  final VoidCallback onTap;

  const _AgendaRow({
    required this.entry,
    required this.category,
    required this.settings,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final dotColor = CategoryColor.parse(
      category?.color ?? '',
      fallback: colors.primary,
    ).start;
    final skipped = entry.isSkipped;

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: colors.border.withValues(alpha: 0.5)),
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final dateWidth = constraints.maxWidth < 300
                ? constraints.maxWidth * 0.17
                : 52.0;
            return Row(
              children: [
                SizedBox(
                  width: dateWidth,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      shortMonthDay(entry.date),
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: skipped ? colors.textSecondary : dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: entry.plan != null
                      ? NameWithStatus(
                          name: entry.name,
                          status: entry.plan!.status,
                          style: TextStyle(
                            fontSize: 13,
                            color: skipped
                                ? colors.textSecondary
                                : colors.textPrimary,
                            decoration: skipped
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        )
                      : Text(
                          entry.name,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.textPrimary,
                          ),
                        ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.3,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      isZeroAmount(entry.amount)
                          ? '—'
                          : formatMoneyFromSettings(entry.amount, settings),
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: isZeroAmount(entry.amount) || skipped
                            ? colors.textSecondary
                            : entry.isIncome
                            ? colors.successColor
                            : colors.textPrimary,
                        decoration: skipped ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MiniMonthCard extends StatelessWidget {
  final _CalendarData data;
  final DateTime? selectedDay;
  final ValueChanged<DateTime> onSelectDay;

  const _MiniMonthCard({
    required this.data,
    required this.selectedDay,
    required this.onSelectDay,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final weeks = <List<DateTime>>[];
    for (var i = 0; i < data.gridDays.length; i += 7) {
      weeks.add(data.gridDays.sublist(i, i + 7));
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${monthShortNames[data.month.month - 1]} ${data.month.year}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final label in weekdayShortNames)
                Expanded(
                  child: Text(
                    label.substring(0, 2),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (final week in weeks)
            Row(
              children: [
                for (final d in week)
                  Expanded(
                    child: _buildMiniDay(context, d),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildMiniDay(BuildContext context, DateTime d) {
    final colors = AppColors.of(context);
    final outside = d.month != data.month.month || d.year != data.month.year;
    final isToday = _sameDay(d, data.today);
    final isSelected = selectedDay != null && _sameDay(d, selectedDay!);
    final bucket = data.bucketFor(d);
    final hasItems = !bucket.isVisibleEmpty(data.mode);
    final hasOverdue = bucket.planned.any((e) => e.isOverdue);

    return InkWell(
      onTap: () => onSelectDay(d),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 30,
        margin: const EdgeInsets.all(1),
        decoration: BoxDecoration(
          color: isSelected
              ? colors.primary.withValues(alpha: 0.2)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: isToday
              ? Border.all(color: colors.primary, width: 1.2)
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${d.day}',
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isToday || isSelected
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: outside
                      ? colors.textSecondary.withValues(alpha: 0.45)
                      : isSelected || isToday
                      ? colors.primary
                      : colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 1),
            Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(
                color: !hasItems
                    ? Colors.transparent
                    : hasOverdue
                    ? colors.warningColor
                    : colors.primary.withValues(alpha: outside ? 0.35 : 0.8),
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Day detail panel (right rail ~340px, stacked below on narrow widths)
// ---------------------------------------------------------------------------

class _DayDetailPanel extends ConsumerWidget {
  final DateTime day;
  final _DayBucket bucket;
  final _CalendarData data;
  final AppSettings settings;
  final VoidCallback onClose;

  const _DayDetailPanel({
    required this.day,
    required this.bucket,
    required this.data,
    required this.settings,
    required this.onClose,
  });

  Future<void> _markPaid(WidgetRef ref, PlanItem item) async {
    final repo = ref.read(paidOccurrenceRepositoryProvider);
    await repo.markPaid(
      occurrenceId: item.occurrence.id,
      templateId: item.occurrence.templateId,
      date: item.occurrence.date,
    );
    ref.invalidate(paidOccurrenceIdsProvider);
  }

  Future<void> _markUnpaid(WidgetRef ref, PlanItem item) async {
    final repo = ref.read(paidOccurrenceRepositoryProvider);
    await repo.markUnpaid(item.occurrence.id);
    ref.invalidate(paidOccurrenceIdsProvider);
  }

  Future<void> _markSkipped(WidgetRef ref, PlanItem item) async {
    final repo = ref.read(skippedOccurrenceRepositoryProvider);
    await repo.markSkipped(
      occurrenceId: item.occurrence.id,
      templateId: item.occurrence.templateId,
      date: item.occurrence.date,
    );
    ref.invalidate(skippedOccurrenceIdsProvider);
  }

  Future<void> _markUnskipped(WidgetRef ref, PlanItem item) async {
    final repo = ref.read(skippedOccurrenceRepositoryProvider);
    await repo.markUnskipped(item.occurrence.id);
    ref.invalidate(skippedOccurrenceIdsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final totals = bucket.totals(data.mode, data.today);
    final combined = data.mode == AppMode.combined;
    final mainPlanned = combined
        ? bucket.planned.where((e) => !e.isPaid).toList()
        : bucket.planned;
    final markedPaid = combined
        ? bucket.planned.where((e) => e.isPaid).toList()
        : const <_CalendarEntry>[];
    Widget statTile(String label, double value, {Color? valueColor}) {
      final zero = isZeroAmount(value);
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: colors.textSecondary),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  zero ? '—' : formatMoneyFromSettings(value, settings),
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: zero
                        ? colors.textSecondary
                        : (valueColor ?? colors.textPrimary),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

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
          Row(
            children: [
              Expanded(
                child: Text(
                  _fullDateLabel(day),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Close day panel',
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: colors.textSecondary,
                ),
                visualDensity: VisualDensity.compact,
                onPressed: onClose,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              statTile(
                'Income',
                totals.income,
                valueColor: colors.successColor,
              ),
              const SizedBox(width: 8),
              statTile('Expenses', totals.expenses),
              const SizedBox(width: 8),
              statTile(
                'Net',
                totals.net,
                valueColor: totals.net >= 0
                    ? colors.successColor
                    : colors.dangerColor,
              ),
            ],
          ),
          if (data.mode != AppMode.actuals && bucket.planned.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              combined
                  ? 'Totals include real transactions plus upcoming planned items not yet paid.'
                  : 'Totals include upcoming planned items not yet paid.',
              style: TextStyle(fontSize: 11, color: colors.textSecondary),
            ),
          ],
          const SizedBox(height: 14),
          if (bucket.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No items on this day.',
                style: TextStyle(fontSize: 13, color: colors.textSecondary),
              ),
            )
          else ...[
            if (mainPlanned.isNotEmpty) ...[
              Text(
                'Planned',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 6),
              for (var i = 0; i < mainPlanned.length; i++)
                _buildPlannedItem(
                  context,
                  ref,
                  mainPlanned[i],
                  isLast: i == mainPlanned.length - 1,
                ),
            ],
            if (mainPlanned.isNotEmpty && bucket.actuals.isNotEmpty)
              const SizedBox(height: 14),
            if (bucket.actuals.isNotEmpty) ...[
              Text(
                'Actual transactions',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 6),
              for (var i = 0; i < bucket.actuals.length; i++)
                _buildActualItem(
                  context,
                  bucket.actuals[i],
                  isLast: i == bucket.actuals.length - 1,
                ),
            ],
            if (markedPaid.isNotEmpty) ...[
              if (mainPlanned.isNotEmpty || bucket.actuals.isNotEmpty) ...[
                const SizedBox(height: 14),
                Divider(height: 1, color: colors.border),
                const SizedBox(height: 12),
              ],
              Opacity(
                opacity: 0.7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Marked paid',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (var i = 0; i < markedPaid.length; i++)
                      _buildPlannedItem(
                        context,
                        ref,
                        markedPaid[i],
                        isLast: i == markedPaid.length - 1,
                      ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildPlannedItem(
    BuildContext context,
    WidgetRef ref,
    _CalendarEntry entry, {
    required bool isLast,
  }) {
    final colors = AppColors.of(context);
    final plan = entry.plan!;
    final cat = data.categoryById[entry.categoryId];
    final dotColor = CategoryColor.parse(
      cat?.color ?? '',
      fallback: colors.primary,
    ).start;
    final skipped = entry.isSkipped;
    final marked =
        plan.status == PlanStatus.paid || plan.status == PlanStatus.skipped;

    Widget actionChip(
      String label,
      Color color,
      VoidCallback onTap,
    ) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: skipped ? colors.textSecondary : dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: NameWithStatus(
                  name: entry.name,
                  status: plan.status,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: skipped
                        ? colors.textSecondary
                        : colors.textPrimary,
                    decoration: skipped ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                isZeroAmount(entry.amount)
                    ? '—'
                    : formatMoneyFromSettings(entry.amount, settings),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isZeroAmount(entry.amount) || skipped
                      ? colors.textSecondary
                      : entry.isIncome
                      ? colors.successColor
                      : colors.textPrimary,
                  decoration: skipped ? TextDecoration.lineThrough : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                if (cat != null && cat.name.isNotEmpty)
                  Text(
                    cat.name,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: colors.textSecondary,
                    ),
                  ),
                if (!marked) ...[
                  actionChip(
                    'Mark paid',
                    colors.successColor,
                    () => _markPaid(ref, plan),
                  ),
                  actionChip(
                    'Skip',
                    colors.textSecondary,
                    () => _markSkipped(ref, plan),
                  ),
                ] else
                  actionChip(
                    'Undo',
                    colors.textSecondary,
                    () => plan.status == PlanStatus.paid
                        ? _markUnpaid(ref, plan)
                        : _markUnskipped(ref, plan),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActualItem(
    BuildContext context,
    _CalendarEntry entry, {
    required bool isLast,
  }) {
    final colors = AppColors.of(context);
    final cat = data.categoryById[entry.categoryId];
    final dotColor = CategoryColor.parse(
      cat?.color ?? '',
      fallback: colors.primary,
    ).start;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.name,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: colors.textPrimary,
                  ),
                ),
                if (cat != null)
                  Text(
                    cat.name,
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
          Text(
            isZeroAmount(entry.amount)
                ? '—'
                : formatMoneyFromSettings(entry.amount, settings),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isZeroAmount(entry.amount)
                  ? colors.textSecondary
                  : entry.isIncome
                  ? colors.successColor
                  : colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
