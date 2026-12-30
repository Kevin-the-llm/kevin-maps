import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Sets alarms in the phone's clock app. Tests give their own.
abstract interface class PhoneAlarm {
  /// Returns whether the clock app took the alarm for the next [time] of day.
  Future<bool> set(DateTime time, String label);
}

/// Returns the phone's alarm, or null on the website.
PhoneAlarm? phoneAlarm() {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  return const ClockAppAlarm();
}

/// AlarmChannel.kt is the other side.
class ClockAppAlarm implements PhoneAlarm {
  const ClockAppAlarm();

  static const _calls = MethodChannel('io.github.kevin_the_llm.kevinmaps/alarm');

  @override
  Future<bool> set(DateTime time, String label) async {
    final alarm = {'hour': time.hour, 'minute': time.minute, 'label': label};
    return await _calls.invokeMethod<bool>('set', alarm) ?? false;
  }
}
