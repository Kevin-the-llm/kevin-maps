import 'package:material_ui/material_ui.dart';

import '../data/trip_time.dart';

/// Says a time as short as it can, like "5:30 PM" or "Sat, Jan 2, 5:30 PM".
String shortTimeText(BuildContext context, DateTime time, DateTime now) {
  final clock = TimeOfDay.fromDateTime(time).format(context);
  if (DateUtils.isSameDay(time, now)) return clock;
  return '${MaterialLocalizations.of(context).formatMediumDate(time)}, $clock';
}

/// Says what the person chose, like "Arrive by 5:30 PM".
String tripTimeText(BuildContext context, TripTime? tripTime, DateTime now) {
  if (tripTime == null) return 'Leave now';
  final words = tripTime.isArrival ? 'Arrive by' : 'Leave at';
  return '$words ${shortTimeText(context, tripTime.time, now)}';
}

/// Says when a trip of [duration] starts and ends, like "Leave at 5:12 PM and
/// arrive at 5:30 PM."
String tripPlanText(BuildContext context, TripTime tripTime, Duration duration, DateTime now) {
  final leaveAt = tripTime.leaveAt(duration);
  final arrival = shortTimeText(context, tripTime.arriveAt(duration, now), now);
  if (!leaveAt.isBefore(now)) {
    return 'Leave at ${shortTimeText(context, leaveAt, now)} and arrive at $arrival.';
  }
  return tripTime.isArrival
      ? "You can't make it by then. Leave now and arrive at $arrival."
      : 'Leave now and arrive at $arrival.';
}
