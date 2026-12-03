import '../entities/projected_transaction.dart';

class ProjectionOccurrence {
  final String id; // unique for this occurrence
  final String templateId; // original projected transaction id
  final String name;
  final double amount;
  final TransactionType type;
  final String categoryId;
  final DateTime date;
  final bool isPaid;
  final RecurrenceType recurrence;

  const ProjectionOccurrence({
    required this.id,
    required this.templateId,
    required this.name,
    required this.amount,
    required this.type,
    required this.categoryId,
    required this.date,
    required this.isPaid,
    required this.recurrence,
  });
}

class ProjectionService {
  /// Expands all projected templates into individual occurrences
  /// between [start] and [end] (inclusive).
  List<ProjectionOccurrence> expand({
    required List<ProjectedTransaction> templates,
    required DateTime start,
    required DateTime end,
  }) {
    final List<ProjectionOccurrence> occurrences = [];

    for (final template in templates) {
      occurrences.addAll(_expandTemplate(template, start, end));
    }

    // Sort by date, then by type (income before expense on same day)
    occurrences.sort((a, b) {
      final dateCompare = a.date.compareTo(b.date);
      if (dateCompare != 0) return dateCompare;
      return a.type == TransactionType.income ? -1 : 1;
    });

    return occurrences;
  }

  List<ProjectionOccurrence> _expandTemplate(
    ProjectedTransaction template,
    DateTime rangeStart,
    DateTime rangeEnd,
  ) {
    final List<ProjectionOccurrence> result = [];

    final DateTime? seriesEnd = template.recurrenceEnd == null
        ? null
        : DateTime(
            template.recurrenceEnd!.year,
            template.recurrenceEnd!.month,
            template.recurrenceEnd!.day,
          );

    DateTime current = DateTime(
      template.startDate.year,
      template.startDate.month,
      template.startDate.day,
    );

    if (current.isAfter(rangeEnd)) return result;

    // One-time
    if (template.recurrence == RecurrenceType.none) {
      if (!current.isBefore(rangeStart) &&
          !current.isAfter(rangeEnd) &&
          (seriesEnd == null || !current.isAfter(seriesEnd))) {
        result.add(_createOccurrence(template, current));
      }
      return result;
    }

    int safety = 0;
    const maxOccurrences = 500;

    while (!current.isAfter(rangeEnd) && safety < maxOccurrences) {
      // Stop generating past the template end date
      if (seriesEnd != null && current.isAfter(seriesEnd)) {
        break;
      }

      if (!current.isBefore(rangeStart)) {
        result.add(_createOccurrence(template, current));
      }

      current = _nextDate(current, template);
      safety++;
    }

    return result;
  }

  DateTime _nextDate(DateTime current, ProjectedTransaction template) {
    switch (template.recurrence) {
      case RecurrenceType.weekly:
        return _addCalendarDays(current, 7);

      case RecurrenceType.biweekly:
        return _addCalendarDays(current, 14);

      case RecurrenceType.monthly:
        return _addMonths(
          current,
          1,
          template.recurrenceDay ?? template.startDate.day,
        );

      case RecurrenceType.twiceMonthly:
        final day1 = template.recurrenceDay ?? template.startDate.day;
        final day2 = template.recurrenceDay2 ?? 15;

        if (current.day == _clampDay(current.year, current.month, day1) ||
            (day1 >= _daysInMonth(current.year, current.month) &&
                current.day == _daysInMonth(current.year, current.month) &&
                day1 >= current.day)) {
          // On (or clamped) day1 → go to day2 same month if day2 > effective day1
          final d1 = _clampDay(current.year, current.month, day1);
          if (day2 > d1) {
            return DateTime(
              current.year,
              current.month,
              _clampDay(current.year, current.month, day2),
            );
          }
          return _dateInMonth(current.year, current.month + 1, day2);
        }

        // On day2 (or other) → day1 next month
        return _dateInMonth(current.year, current.month + 1, day1);

      case RecurrenceType.quarterly:
        return _addMonths(
          current,
          3,
          template.recurrenceDay ?? template.startDate.day,
        );

      case RecurrenceType.yearly:
        final preferred = template.recurrenceDay ?? template.startDate.day;
        return _dateInMonth(current.year + 1, current.month, preferred);

      case RecurrenceType.none:
        return _addCalendarDays(current, 36500);
    }
  }

  /// Advances by calendar days (DST-safe).
  /// Dart’s DateTime constructor normalizes day overflow correctly.
  DateTime _addCalendarDays(DateTime date, int days) {
    return DateTime(date.year, date.month, date.day + days);
  }

  int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  int _clampDay(int year, int month, int preferredDay) {
    final last = _daysInMonth(year, month);
    return preferredDay > last ? last : preferredDay;
  }

  DateTime _dateInMonth(int year, int month, int preferredDay) {
    // Normalize month overflow (month + 1 from Dec, etc.)
    final normalized = DateTime(year, month, 1);
    return DateTime(
      normalized.year,
      normalized.month,
      _clampDay(normalized.year, normalized.month, preferredDay),
    );
  }

  DateTime _addMonths(DateTime from, int months, int preferredDay) {
    return _dateInMonth(from.year, from.month + months, preferredDay);
  }

  ProjectionOccurrence _createOccurrence(
    ProjectedTransaction template,
    DateTime date,
  ) {
    return ProjectionOccurrence(
      id: '${template.id}_${date.toIso8601String().substring(0, 10)}',
      templateId: template.id,
      name: template.name,
      amount: template.amount,
      type: template.type,
      categoryId: template.categoryId,
      date: date,
      isPaid: template.isPaid, // temporary - will become per-occurrence later
      recurrence: template.recurrence,
    );
  }

  /// Calculates running balance
  List<double> calculateRunningBalance({
    required List<ProjectionOccurrence> occurrences,
    required double startingBalance,
  }) {
    double balance = startingBalance;
    final List<double> balances = [];

    for (final occ in occurrences) {
      if (occ.type == TransactionType.income) {
        balance += occ.amount;
      } else {
        balance -= occ.amount;
      }
      balances.add(balance);
    }

    return balances;
  }
}
