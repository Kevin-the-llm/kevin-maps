import 'package:material_ui/material_ui.dart';

import '../data/phone_alarm.dart';

/// Sets an alarm for when the person has to leave. Shows nothing where that
/// can't work.
class LeaveAlarmButton extends StatelessWidget {
  const LeaveAlarmButton({
    super.key,
    required this.leaveAt,
    required this.destination,
    required this.alarm,
    this.now = DateTime.now,
  });

  final DateTime leaveAt;
  final String destination;

  /// Null where the app can't set one.
  final PhoneAlarm? alarm;

  /// Tests give their own clock.
  final DateTime Function() now;

  /// An alarm has an hour and a minute, and no day. So its minute must not have
  /// begun, and it only works for the next 24 hours.
  bool _canSetAlarm() {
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
    final time = TimeOfDay.fromDateTime(leaveAt).format(context);
    final isSet = await alarm!.set(leaveAt, 'Leave for $destination');
    final words = isSet ? 'The alarm is set for $time.' : "The phone's clock took no alarm.";
    messenger.showSnackBar(SnackBar(content: Text(words)));
  }

  @override
  Widget build(BuildContext context) {
    if (alarm == null || !_canSetAlarm()) return const SizedBox.shrink();
    return FilledButton.tonalIcon(
      onPressed: () => _setAlarm(context),
      icon: const Icon(Icons.alarm_add),
      label: Text('Set an alarm for ${TimeOfDay.fromDateTime(leaveAt).format(context)}'),
    );
  }
}
