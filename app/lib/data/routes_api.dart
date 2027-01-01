import 'polyline.dart';
import 'models.dart';
import 'road_news.dart';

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

/// A stop on the way that the person added.
class AddedStop {
  const AddedStop({required this.name, required this.point, required this.metersFromEnd});

  final String name;
  final GeoPoint point;

  /// How far before the destination it comes. Stays the same as the trip goes on.
  final double metersFromEnd;
}

/// One way to get there.
class TripRoute {
  const TripRoute({
    required this.duration,
    required this.distanceKm,
    required this.roads,
    required this.points,
    this.stops = const [],
    this.json = const {},
    this.news = const RoadNews(),
  });

  /// Reads a route in the format that Valhalla shares with OSRM.
  factory TripRoute.fromJson(Map<String, Object?> json, {RoadNews news = const RoadNews()}) {
    final roads = <String>[];
    final stops = <GeoPoint>[];
    for (final leg in (json['legs'] as List<Object?>).cast<Map<String, Object?>>()) {
      final summary = leg['summary'] as String;
      if (summary.isNotEmpty) roads.add(summary);
      stops.add(_endOfLeg(leg));
    }
    return TripRoute(
      duration: Duration(seconds: (json['duration'] as num).round()),
      distanceKm: (json['distance'] as num) / 1000,
      roads: roads.join(', '),
      points: decodePolyline(json['geometry'] as String),
      stops: stops,
      json: json,
      news: news,
    );
  }

  /// A leg ends at a stop, with the step that says so.
  static GeoPoint _endOfLeg(Map<String, Object?> leg) {
    final lastStep = (leg['steps'] as List<Object?>).last as Map<String, Object?>;
    final maneuver = lastStep['maneuver'] as Map<String, Object?>;
    final location = (maneuver['location'] as List<Object?>).cast<num>();
    return GeoPoint(location[1].toDouble(), location[0].toDouble());
  }

  /// How long it takes without traffic.
  final Duration duration;

  /// How long it takes in the traffic that the sensors see now.
  Duration get durationNow => duration + news.addedTime;
  final double distanceKm;

  /// The main roads, like "I 235 East, I 35 North". Can be empty.
  final String roads;
  final List<GeoPoint> points;

  /// Where the route stops, with the destination as the last one.
  final List<GeoPoint> stops;

  /// The route as the server sent it, with every turn. Empty in the demo.
  final Map<String, Object?> json;

  /// The steps of the whole route, in the order of the trip.
  List<Map<String, Object?>> get steps {
    final legs = json['legs'] as List<Object?>? ?? const [];
    return [
      for (final leg in legs.cast<Map<String, Object?>>())
        ...(leg['steps'] as List<Object?>).cast<Map<String, Object?>>(),
    ];
  }

  /// The speed limit this far before the end, in miles per hour. Null where
  /// nobody knows it, and in a route for a walk.
  int? speedLimitAt(double metersFromEnd) {
    final changes = (json['speed_limits'] as List<Object?>? ?? const []);
    int? limit;
    for (final change in changes.cast<Map<String, Object?>>()) {
      if ((change['meters_from_end'] as num) < metersFromEnd) break;
      limit = change['mph'] as int?;
    }
    return limit;
  }

  /// Says how far before the end each of the [stops] on this route comes. They
  /// have to be in the order of the trip.
  List<AddedStop> placeStops(List<AddedStop> stops) {
    final legs = (json['legs'] as List<Object?>? ?? const []).cast<Map<String, Object?>>();
    // The demo's route has no legs.
    if (legs.length != stops.length + 1) return stops;
    final placedStops = <AddedStop>[];
    var metersFromEnd = 0.0;
    for (var index = stops.length - 1; index >= 0; index--) {
      metersFromEnd += (legs[index + 1]['distance'] as num).toDouble();
      final stop = stops[index];
      placedStops.add(AddedStop(name: stop.name, point: stop.point, metersFromEnd: metersFromEnd));
    }
    return placedStops.reversed.toList();
  }

  /// The same route with newer [news] about it.
  TripRoute withNews(RoadNews news) {
    return TripRoute(
      duration: duration,
      distanceKm: distanceKm,
      roads: roads,
      points: points,
      stops: stops,
      json: json,
      news: news,
    );
  }

  /// Closures, crashes, roadwork and slow traffic on the way.
  final RoadNews news;
}

/// Works out the ways between two places.
abstract class RoutesApi {
  /// Returns up to three routes, the best one first. With stops in [via] on the
  /// way there is only one. Throws ServerRefused, or
  /// NotHome when the server can't be reached.
  Future<List<TripRoute>> findRoutes(
    GeoPoint start,
    GeoPoint destination,
    TravelMode mode, {
    List<GeoPoint> via = const [],
  });

  /// Returns what happens now on a route from an earlier answer. Throws like
  /// [findRoutes].
  Future<RoadNews> findNews(TripRoute route, TravelMode mode);
}
