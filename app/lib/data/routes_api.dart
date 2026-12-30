import 'polyline.dart';
import 'models.dart';

/// How a person travels. The names are the ones that the server knows.
enum TravelMode { drive, walk, cycle }

/// One end of a trip.
class TripEnd {
  const TripEnd({required this.name, required this.point, this.isMyLocation = false});

  final String name;
  final GeoPoint point;

  /// Whether this is where the person was when they asked.
  final bool isMyLocation;
}

/// One way to get there.
class TripRoute {
  const TripRoute({
    required this.duration,
    required this.distanceKm,
    required this.roads,
    required this.points,
    this.json = const {},
  });

  /// Reads a route in the format that Valhalla shares with OSRM.
  factory TripRoute.fromJson(Map<String, Object?> json) {
    final roads = <String>[];
    for (final leg in json['legs'] as List<Object?>) {
      final summary = (leg as Map<String, Object?>)['summary'] as String;
      if (summary.isNotEmpty) roads.add(summary);
    }
    return TripRoute(
      duration: Duration(seconds: (json['duration'] as num).round()),
      distanceKm: (json['distance'] as num) / 1000,
      roads: roads.join(', '),
      points: decodePolyline(json['geometry'] as String),
      json: json,
    );
  }

  final Duration duration;
  final double distanceKm;

  /// The main roads, like "I 235 East, I 35 North". Can be empty.
  final String roads;
  final List<GeoPoint> points;

  /// The route as the server sent it, with every turn. Empty in the demo.
  final Map<String, Object?> json;
}

/// Works out the ways between two places.
abstract class RoutesApi {
  /// Returns up to three routes, the best one first. Throws ServerRefused, or
  /// NotHome when the server can't be reached.
  Future<List<TripRoute>> findRoutes(GeoPoint start, GeoPoint destination, TravelMode mode);
}
