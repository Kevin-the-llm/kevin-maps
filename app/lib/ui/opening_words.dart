import 'package:material_ui/material_ui.dart';

import '../data/opening_hours.dart';

/// Says whether a place is open, like "Open until 9:00 PM" or "Closed. Opens
/// Thu, Dec 31, 8:00 AM".
String openingText(BuildContext context, OpeningHours hours, DateTime now) {
  final status = hours.statusAt(now);
  final changesAt = status.changesAt;
  if (changesAt == null) return 'Always open';
  final time = TimeOfDay.fromDateTime(changesAt).format(context);
  final day = MaterialLocalizations.of(context).formatMediumDate(changesAt);
  if (status.isOpen) {
    // A bar that closes at 2 in the night still closes "tonight".
    final closesWithinADay = changesAt.difference(now) < const Duration(days: 1);
    return closesWithinADay ? 'Open until $time' : 'Open until $day, $time';
  }
  if (DateUtils.isSameDay(changesAt, now)) return 'Closed. Opens at $time';
  return 'Closed. Opens $day, $time';
}
