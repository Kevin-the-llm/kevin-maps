import 'package:kevin_sign_in/kevin_sign_in.dart';

import 'maps_server.dart';
import 'models.dart';
import 'route_ahead.dart';
import 'routes_api.dart';
import 'search_api.dart';

/// The words that find the most needed stops on the server.
const gasWords = 'gas station';
const foodWords = 'restaurant';
const restroomWords = 'restroom';

/// The server gives three places, mostly near the start of what it is asked. So
/// it is asked for each ten miles, and no part of the trip has a long gap.
const _stretchMeters = 16000.0;

/// Closer than this, it is too late to turn off.
const _shortestAheadMeters = 300;
const _mostPlaces = 3;

/// A place, and how far before the end of the route it comes.
class _KeptPlace {
  const _KeptPlace(this.found, this.metersFromEnd);

  final PlaceAhead found;
  final double metersFromEnd;
}

/// Gas, food and restrooms along one route, kept for when the connection is
/// gone. They are only in memory, so they end with the trip.
class PlacesOnTrip {
  PlacesOnTrip(this._searchApi, this._route, this._mode);

  final SearchApi _searchApi;
  final List<GeoPoint> _route;
  final TravelMode _mode;
  final _kept = <String, List<_KeptPlace>>{gasWords: [], foodWords: [], restroomWords: []};
  bool _isComplete = false;
  bool _isCancelled = false;

  /// Stops asking, because the trip ended or has another route.
  void cancel() => _isCancelled = true;

  /// Asks for the places, the nearest stretch first. Keeps what it has when the
  /// connection ends.
  Future<void> load() async {
    try {
      for (final stretch in routeStretches(_route, _stretchMeters)) {
        for (final words in _kept.keys) {
          if (_isCancelled) return;
          await _loadStretch(words, stretch);
        }
      }
      _isComplete = true;
    } on NotHome {
      return;
    } on SignInAgain {
      return;
    } on ServerRefused {
      return;
    }
  }

  Future<void> _loadStretch(String words, RouteStretch stretch) async {
    final places = await _searchApi.searchAlong(words, stretch.points, _mode);
    final kept = _kept[words]!;
    for (final found in places) {
      // The stretches overlap a little, so two of them can have the same place.
      final isKnown = kept.any((other) => other.found.place.point.isSameAs(found.place.point));
      if (isKnown) continue;
      final metersFromEnd = stretch.metersFromEnd - found.place.distanceKm * 1000;
      kept.add(_KeptPlace(found, metersFromEnd));
    }
  }

  /// Returns the next places for [words], or null when it can't know them.
  List<PlaceAhead>? find(String words, double metersLeft) {
    final kept = _kept[words];
    if (kept == null) return null;
    final ahead = [
      for (final place in kept)
        if (metersLeft - place.metersFromEnd > _shortestAheadMeters) place,
    ];
    if (ahead.isEmpty && !_isComplete) return null;
    ahead.sort((a, b) => b.metersFromEnd.compareTo(a.metersFromEnd));
    return [
      for (final place in ahead.take(_mostPlaces))
        place.found.withDistance((metersLeft - place.metersFromEnd) / 1000),
    ];
  }
}
