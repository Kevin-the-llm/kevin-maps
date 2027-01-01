/// When a person wants to leave or to arrive.
class TripTime {
  const TripTime({required this.time, required this.isArrival});

  final DateTime time;

  /// Whether [time] is when they want to be there, and not when they leave.
  final bool isArrival;

  /// When a trip of [duration] has to begin.
  DateTime leaveAt(Duration duration) => isArrival ? time.subtract(duration) : time;

  /// When a trip of [duration] ends, if it begins no earlier than [now].
  DateTime arriveAt(Duration duration, DateTime now) {
    final leaveAt = this.leaveAt(duration);
    final start = leaveAt.isBefore(now) ? now : leaveAt;
    return start.add(duration);
  }
}
