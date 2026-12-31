import 'package:material_ui/material_ui.dart';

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
String arrivalText(BuildContext context, SharedTrip trip, DateTime now) {
  final name = trip.person.name;
  if (trip.arrival.isBefore(now)) return '$name should be there now';
  return '$name arrives at ${TimeOfDay.fromDateTime(trip.arrival).format(context)}';
}

/// Says where somebody goes, like "Going home".
String goingText(SharedTrip trip) {
  final destination = trip.report.destination.name;
  if (destination == 'Home') return 'Going home';
  return destination.isEmpty ? 'On a trip' : 'Going to $destination';
}

/// Says what was left of a trip at the last report, like "12 min, 5.1 mi".
String whatIsLeftText(SharedTrip trip) =>
    '${durationText(trip.report.timeLeft)}, ${milesText(trip.report.kmLeft)}';

/// Says how old a position is, like "Seen 20 seconds ago".
String seenText(SharedTrip trip, DateTime now) {
  final age = now.difference(trip.seenAt);
  if (age.inSeconds < 5) return 'Seen just now';
  if (age.inMinutes < 1) return 'Seen ${age.inSeconds} seconds ago';
  return age.inMinutes == 1 ? 'Seen 1 minute ago' : 'Seen ${age.inMinutes} minutes ago';
}
