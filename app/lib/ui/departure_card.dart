import 'package:material_ui/material_ui.dart';

import '../data/ask_kevin.dart';
import '../data/phone_alarm.dart';
import 'duration_words.dart';
import 'kevin_mark.dart';

/// Says when the person has to leave for an event, and can set an alarm for it.
class DepartureCard extends StatelessWidget {
  const DepartureCard({super.key, required this.departure, this.alarm, this.now = DateTime.now});

  final Departure departure;

  /// Null where the app can't set one.
  final PhoneAlarm? alarm;

  /// Tests give their own clock.
  final DateTime Function() now;

  /// An alarm has an hour and a minute, and no day. So its minute must not have
  /// begun, and it only works for the next 24 hours.
  bool _canSetAlarm() {
    final leaveAt = departure.leaveAt;
    final minuteBegins = leaveAt.copyWith(second: 0, millisecond: 0, microsecond: 0);
    return minuteBegins.isAfter(now()) && leaveAt.difference(now()).inHours < 24;
  }

  Future<void> _setAlarm(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    // The button can be on the screen for a long time.
    if (!_canSetAlarm()) {
      messenger.showSnackBar(const SnackBar(content: Text('It is time to leave now.')));
      return;
    }
    final time = _timeText(context, departure.leaveAt);
    final isSet = await alarm!.set(departure.leaveAt, 'Leave for ${departure.event.place.name}');
    final words = isSet ? 'The alarm is set for $time.' : "The phone's clock took no alarm.";
    messenger.showSnackBar(SnackBar(content: Text(words)));
  }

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
        if (_canSetAlarm() && alarm != null)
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
    if (DateUtils.isSameDay(leaveAt, now())) return 'Leave by $time.';
    final day = MaterialLocalizations.of(context).formatMediumDate(leaveAt);
    return 'Leave on $day by $time.';
  }

  String _timeText(BuildContext context, DateTime time) =>
      TimeOfDay.fromDateTime(time).format(context);
}
