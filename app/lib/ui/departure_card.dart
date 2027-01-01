import 'package:material_ui/material_ui.dart';

import '../data/ask_kevin.dart';
import '../data/phone_alarm.dart';
import 'duration_words.dart';
import 'kevin_mark.dart';
import 'leave_alarm_button.dart';

/// Says when the person has to leave for an event, and can set an alarm for it.
class DepartureCard extends StatelessWidget {
  const DepartureCard({super.key, required this.departure, this.alarm, this.now = DateTime.now});

  final Departure departure;

  /// Null where the app can't set one.
  final PhoneAlarm? alarm;

  /// Tests give their own clock.
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Row(
          spacing: 12,
          children: [
            const KevinMark(size: 40),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  departure.leaveAt.isBefore(now()) ? 'Leave now.' : _leaveText(context),
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
        Text(
          'The way there takes ${durationText(departure.tripTime)} without traffic.',
          style: const TextStyle(fontSize: 17),
        ),
        LeaveAlarmButton(
          leaveAt: departure.leaveAt,
          destination: departure.event.place.name,
          alarm: alarm,
          now: now,
        ),
      ],
    );
  }

  String _leaveText(BuildContext context) {
    final leaveAt = departure.leaveAt;
    final time = _timeText(context, leaveAt);
    if (DateUtils.isSameDay(leaveAt, now())) return 'Leave by $time.';
    final day = MaterialLocalizations.of(context).formatMediumDate(leaveAt);
    return 'Leave on $day by $time.';
  }

  String _timeText(BuildContext context, DateTime time) =>
      TimeOfDay.fromDateTime(time).format(context);
}
