import 'package:flutter/foundation.dart';

import 'ongoing_trip.dart';

/// The trip that is going on now, if any. The phone and the car's screen can
/// both start and end it. Tells its listeners when one begins or ends.
class Trips extends ChangeNotifier {
  OngoingTrip? _current;
  bool _isStarting = false;

  OngoingTrip? get current => _current;

  /// Ends the trip before, and starts [trip]. Returns why it can't, or null.
  Future<String?> start(OngoingTrip trip) async {
    // Two taps on the button would start two trips.
    if (_isStarting) return null;
    end();
    final String? problem;
    _isStarting = true;
    try {
      problem = await trip.start();
    } catch (_) {
      trip.dispose();
      rethrow;
    } finally {
      _isStarting = false;
    }
    if (problem != null) {
      trip.dispose();
      return problem;
    }
    trip.onEndedOutside = end;
    _current = trip;
    notifyListeners();
    return null;
  }

  void end() {
    final trip = _current;
    if (trip == null) return;
    _current = null;
    trip.dispose();
    notifyListeners();
  }
}
