import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'models.dart';

/// The part of sharing that the phone does, also while the app is closed.
/// Tests give their own.
abstract interface class PlaceReporter {
  /// Calls [report] every now and then with where the phone is.
  void listen(Future<void> Function(GeoPoint position) report);

  /// Returns the choice that [start] got, or null when nothing is shared.
  Future<String?> readChoice();

  /// Keeps [choice] and starts to report.
  Future<void> start(String choice);

  /// Forgets the choice and stops to report.
  Future<void> stop();

  /// Returns where the phone is, or null when it can't tell.
  Future<GeoPoint?> find();
}

/// Returns the phone's reporter, or null on the website.
PlaceReporter? phonePlaceReporter() {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  return const PhonePlaceReporter();
}

/// PlaceChannel.kt is the other side.
class PhonePlaceReporter implements PlaceReporter {
  const PhonePlaceReporter();

  static const _line = MethodChannel('io.github.kevin_the_llm.kevinmaps/place');

  @override
  void listen(Future<void> Function(GeoPoint position) report) {
    _line.setMethodCallHandler((call) => report(_readPosition(call.arguments as Object)));
  }

  @override
  Future<String?> readChoice() async {
    try {
      return await _line.invokeMethod<String>('readChoice');
    } on MissingPluginException {
      // Another Kevin app started this one, only to ask for the login.
      return null;
    }
  }

  @override
  Future<void> start(String choice) => _line.invokeMethod<void>('start', choice);

  @override
  Future<void> stop() async {
    try {
      await _line.invokeMethod<void>('stop');
    } on MissingPluginException {
      // As above. The next report sees that nobody is signed in, and stops.
    }
  }

  @override
  Future<GeoPoint?> find() async {
    final position = await _line.invokeMethod<Object>('find');
    return position == null ? null : _readPosition(position);
  }

  GeoPoint _readPosition(Object position) {
    final numbers = position as Map<Object?, Object?>;
    return GeoPoint(numbers['latitude'] as double, numbers['longitude'] as double);
  }
}
