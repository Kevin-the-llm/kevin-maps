import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/route_ahead.dart';
import '../data/sharing_api.dart';
import 'distance_words.dart';
import 'duration_words.dart';

/// Lists names, like "Sam", "Sam and Robin" or "Sam, Robin and Kim".
String namesText(List<Person> people) {
  final names = [for (final person in people) person.name];
  if (names.length < 2) return names.join();
  final last = names.removeLast();
  return '${names.join(', ')} and $last';
}

/// Says when somebody arrives, like "Sam arrives at 5:42 PM".
String arrivalText(BuildContext context, SharedPlace place, TripReport trip, DateTime now) {
  final name = place.person.name;
  final arrival = place.seenAt.add(trip.timeLeft);
  if (arrival.isBefore(now)) return '$name should be there now';
  return '$name arrives at ${TimeOfDay.fromDateTime(arrival).format(context)}';
}

/// Says where somebody goes, like "Going home".
String goingText(TripReport trip) {
  final destination = trip.destination.name;
  if (destination == 'Home') return 'Going home';
  return destination.isEmpty ? 'On a trip' : 'Going to $destination';
}

/// Says what was left of a trip at the last report, like "12 min, 5.1 mi".
String whatIsLeftText(TripReport trip) =>
    '${durationText(trip.timeLeft)}, ${milesText(trip.kmLeft)}';

/// Says how far away somebody is, like "2.3 mi from you", or nothing when the
/// app doesn't know where this person is.
String? distanceText(SharedPlace place, GeoPoint? myLocation) {
  if (myLocation == null) return null;
  return '${milesText(metersBetween(myLocation, place.position) / 1000)} from you';
}

/// Says when sharing ends, like "Until 6:20 PM".
String untilText(BuildContext context, DateTime? until) {
  if (until == null) return 'Until you stop';
  if (until.hour == 0 && until.minute == 0) return 'Until midnight';
  return 'Until ${TimeOfDay.fromDateTime(until).format(context)}';
}

/// Says how old a position is, like "Seen 20 seconds ago".
String seenText(SharedPlace place, DateTime now) {
  final age = now.difference(place.seenAt);
  if (age.inSeconds < 5) return 'Seen just now';
  if (age.inMinutes < 1) return 'Seen ${age.inSeconds} seconds ago';
  if (age.inHours < 1) return 'Seen ${_count(age.inMinutes, 'minute')} ago';
  return 'Seen ${_count(age.inHours, 'hour')} ago';
}

String _count(int number, String unit) => number == 1 ? '1 $unit' : '$number ${unit}s';
