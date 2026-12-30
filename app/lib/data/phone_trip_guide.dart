import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'routes_api.dart';
import 'trip_guide.dart';

/// The guide of this phone, or null on the website, which has none.
TripGuide? phoneTripGuide() {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  return const PhoneTripGuide();
}

/// Guides a trip with Ferrostar. TripChannel.kt is the other side.
class PhoneTripGuide implements TripGuide {
  const PhoneTripGuide();

  static const _calls = MethodChannel('io.github.kevin_the_llm.kevinmaps/trip');
  static const _updates = EventChannel('io.github.kevin_the_llm.kevinmaps/trip_updates');

  @override
  Stream<TripUpdate> get updates {
    return _updates.receiveBroadcastStream().map(
      (update) => TripUpdate.fromMap(update as Map<Object?, Object?>),
    );
  }

  @override
  Future<void> start(TripRoute route) async {
    // For the notification with the next turn. The trip works without it too.
    await Permission.notification.request();
    await _calls.invokeMethod<void>('start', _answerWith(route));
  }

  @override
  Future<void> replaceRoute(TripRoute route) =>
      _calls.invokeMethod<void>('replaceRoute', _answerWith(route));

  @override
  Future<void> setMuted(bool isMuted) => _calls.invokeMethod<void>('setMuted', isMuted);

  @override
  Future<void> stop() => _calls.invokeMethod<void>('stop');

  /// Ferrostar reads a whole answer of a routing server, so this makes one.
  String _answerWith(TripRoute route) {
    final ends = [route.points.first, route.points.last];
    return jsonEncode({
      'code': 'Ok',
      'routes': [route.json],
      'waypoints': [
        for (final end in ends)
          {
            'location': [end.longitude, end.latitude],
          },
      ],
    });
  }
}
