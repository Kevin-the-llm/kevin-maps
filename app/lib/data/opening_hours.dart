/// Whether a place is open, and when that changes.
class OpenStatus {
  const OpenStatus({required this.isOpen, this.changesAt});

  final bool isOpen;

  /// Null when it is always open.
  final DateTime? changesAt;
}

/// When a place is open in a usual week. Holidays can differ.
class OpeningHours {
  /// Has a list for each day from Monday on, with [from, to] in minutes after
  /// midnight. A night that goes on after midnight has more than 24 hours.
  const OpeningHours(this.week);

  /// Reads the week as the server sends it, or returns null without one.
  static OpeningHours? fromJson(Object? json) {
    if (json == null) return null;
    final week = <List<(int, int)>>[];
    for (final day in json as List<Object?>) {
      final spans = <(int, int)>[];
      for (final span in day as List<Object?>) {
        final [from, to] = (span as List<Object?>).cast<int>();
        spans.add((from, to));
      }
      week.add(spans);
    }
    return OpeningHours(week);
  }

  final List<List<(int, int)>> week;

  /// Returns the status at a time where the place is.
  OpenStatus statusAt(DateTime now) {
    final spans = _listSpans(now);
    var closesAt = now;
    // One span can go on in the next one, like a day of 24 hours.
    for (final (opens, closes) in spans) {
      if (!opens.isAfter(closesAt) && closes.isAfter(closesAt)) closesAt = closes;
    }
    if (closesAt.isAfter(now)) {
      // Even a place that closes once a week does so within seven days.
      final sameTimeNextWeek = _timeOn(
        DateTime(now.year, now.month, now.day + DateTime.daysPerWeek),
        now.hour * 60 + now.minute,
      );
      final isAlwaysOpen = closesAt.isAfter(sameTimeNextWeek);
      return OpenStatus(isOpen: true, changesAt: isAlwaysOpen ? null : closesAt);
    }
    final (opensAt, _) = spans.firstWhere((span) => span.$1.isAfter(now));
    return OpenStatus(isOpen: false, changesAt: opensAt);
  }

  /// Returns when the place opens and closes from yesterday until the same day
  /// next week, in order.
  List<(DateTime, DateTime)> _listSpans(DateTime now) {
    final spans = <(DateTime, DateTime)>[];
    for (var daysAhead = -1; daysAhead <= DateTime.daysPerWeek; daysAhead++) {
      final day = DateTime(now.year, now.month, now.day + daysAhead);
      for (final (from, to) in week[day.weekday - 1]) {
        spans.add((_timeOn(day, from), _timeOn(day, to)));
      }
    }
    spans.sort((a, b) => a.$1.compareTo(b.$1));
    return spans;
  }

  /// Counts by the clock, because a day can have 23 or 25 hours.
  DateTime _timeOn(DateTime day, int minutes) => DateTime(day.year, day.month, day.day, 0, minutes);
}
