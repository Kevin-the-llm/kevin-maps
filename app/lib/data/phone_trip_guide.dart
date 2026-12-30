import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'routes_api.dart';
import 'trip_guide.dart';
import 'trip_map.dart';

/// The guide of this phone, or null on the website, which has none.
TripGuide? phoneTripGuide(String? serverAddress) {
  if (serverAddress == null) return null;
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  return PhoneTripGuide(serverAddress);
}

/// Guides a trip with Ferrostar. TripChannel.kt is the other side.
class PhoneTripGuide implements TripGuide {
  const PhoneTripGuide(this.serverAddress);

  /// Where the map comes from.
  final String serverAddress;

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
    await _askForNotification();
    // Asked before the start, so that a stop always comes after it.
    unawaited(_saveMap(route));
    await _calls.invokeMethod<void>('start', {
      'route': _answerWith(route),
      // For the map on the car's screen.
      'mapServer': serverAddress,
    });
  }

  @override
  Future<void> replaceRoute(TripRoute route) async {
    unawaited(_saveMap(route));
    await _calls.invokeMethod<void>('replaceRoute', _answerWith(route));
  }

  @override
  Future<void> setMuted(bool isMuted) => _calls.invokeMethod<void>('setMuted', isMuted);

  @override
  Future<void> stop() => _calls.invokeMethod<void>('stop');

  /// For the notification with the next turn. The trip works without it too.
  Future<void> _askForNotification() async {
    try {
      await Permission.notification.request();
    } on PlatformException {
      // The car starts a trip without a screen on the phone that could ask.
      return;
    }
  }

  /// Saves the map along the route, for where there is no connection. The trip
  /// works without it too.
  Future<void> _saveMap(TripRoute route) async {
    try {
      await _calls.invokeMethod<void>('saveMap', {
        'styleAddress': tripMapStyleAddress(serverAddress),
        'style': tripMapStyle(serverAddress),
        'lines': linesAroundRoute(route.points),
      });
    } on PlatformException {
      return;
    }
  }

  /// Ferrostar reads a whole answer of a routing server, so this makes one.
  String _answerWith(TripRoute route) {
    return jsonEncode({
      'code': 'Ok',
      'routes': [route.json],
      'waypoints': [
        for (final stop in [route.points.first, ...route.stops])
          {
            'location': [stop.longitude, stop.latitude],
          },
      ],
    });
  }
}
