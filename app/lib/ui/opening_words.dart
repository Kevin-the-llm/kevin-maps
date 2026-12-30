import 'package:material_ui/material_ui.dart';

import '../data/opening_hours.dart';

/// Says whether a place is open, like "Open until 9:00 PM" or "Closed. Opens
/// Thu, Dec 31, 8:00 AM".
String openingText(BuildContext context, OpeningHours hours, DateTime now) {
  final status = hours.statusAt(now);
  final changesAt = status.changesAt;
  if (changesAt == null) return 'Always open';
  final time = TimeOfDay.fromDateTime(changesAt).format(context);
  if (status.isOpen) return 'Open until $time';
  if (DateUtils.isSameDay(changesAt, now)) return 'Closed. Opens at $time';
  final day = MaterialLocalizations.of(context).formatMediumDate(changesAt);
  return 'Closed. Opens $day, $time';
}
