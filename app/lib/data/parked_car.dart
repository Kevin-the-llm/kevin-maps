import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'kept_values.dart';
import 'models.dart';

/// Where the car stands, and since when.
class ParkingSpot {
  const ParkingSpot({required this.point, required this.parkedAt});

  final GeoPoint point;
  final DateTime parkedAt;
}

/// Remembers where the person parked, on this phone only. Nobody else hears of
/// it, and neither does the server. Tells its listeners of each change.
class ParkedCar extends ChangeNotifier {
  ParkedCar(this._kept, {this.now = DateTime.now});

  final KeptValues _kept;

  /// Tests give their own clock.
  final DateTime Function() now;

  static const _name = 'parked_car';

  /// After that the car is most likely somewhere else.
  static const _longestStay = Duration(days: 2);

  ParkingSpot? _spot;

  /// Null when nobody knows where the car is.
  ParkingSpot? get spot {
    final spot = _spot;
    if (spot == null) return null;
    if (now().difference(spot.parkedAt) > _longestStay) {
      // Off the phone too, not only off the screen.
      _spot = null;
      unawaited(_kept.remove(_name));
    }
    return _spot;
  }

  /// Reads the spot from before the app was closed.
  Future<void> load() async {
    final text = await _kept.read(_name);
    // A trip can already have parked the car in the meantime.
    if (text == null || _spot != null) return;
    final json = jsonDecode(text) as Map<String, Object?>;
    _spot = ParkingSpot(
      point: readPosition(json),
      parkedAt: DateTime.parse(json['parked_at'] as String),
    );
    if (spot != null) notifyListeners();
  }

  Future<void> park(GeoPoint point) async {
    final spot = ParkingSpot(point: point, parkedAt: now());
    _spot = spot;
    notifyListeners();
    final json = {...positionJson(point), 'parked_at': spot.parkedAt.toIso8601String()};
    await _kept.write(_name, jsonEncode(json));
  }

  Future<void> forget() async {
    _spot = null;
    notifyListeners();
    await _kept.remove(_name);
  }
}
