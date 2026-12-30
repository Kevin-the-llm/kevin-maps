import 'package:material_ui/material_ui.dart';

import '../data/ask_kevin.dart';
import '../data/phone_alarm.dart';
import 'duration_words.dart';
import 'kevin_mark.dart';

/// Says when the person has to leave for an event, and can set an alarm for it.
class DepartureCard extends StatelessWidget {
  const DepartureCard({super.key, required this.departure, this.alarm});

  final Departure departure;

  /// Null where the app can't set one.
  final PhoneAlarm? alarm;

  Future<void> _setAlarm(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final time = _timeText(context, departure.leaveAt);
    final isSet = await alarm!.set(departure.leaveAt, 'Leave for ${departure.event.place.name}');
    final words = isSet ? 'The alarm is set for $time.' : "The phone's clock took no alarm.";
    messenger.showSnackBar(SnackBar(content: Text(words)));
  }

  @override
  Widget build(BuildContext context) {
    final timeUntilLeaving = departure.leaveAt.difference(DateTime.now());
    // An alarm has a time and no day, so it only works for the next day.
    final canSetAlarm = timeUntilLeaving > Duration.zero && timeUntilLeaving.inHours < 24;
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
                  timeUntilLeaving.isNegative ? 'Leave now.' : _leaveText(context),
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
        if (canSetAlarm && alarm != null)
          FilledButton.tonalIcon(
            onPressed: () => _setAlarm(context),
            icon: const Icon(Icons.alarm_add),
            label: Text('Set an alarm for ${_timeText(context, departure.leaveAt)}'),
          ),
      ],
    );
  }

  String _leaveText(BuildContext context) {
    final leaveAt = departure.leaveAt;
    final time = _timeText(context, leaveAt);
    if (DateUtils.isSameDay(leaveAt, DateTime.now())) return 'Leave by $time.';
    final day = MaterialLocalizations.of(context).formatMediumDate(leaveAt);
    return 'Leave on $day by $time.';
  }

  String _timeText(BuildContext context, DateTime time) =>
      TimeOfDay.fromDateTime(time).format(context);
}
