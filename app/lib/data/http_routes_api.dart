import 'maps_server.dart';
import 'models.dart';
import 'road_news.dart';
import 'routes_api.dart';
import 'unwanted_roads.dart';

/// The real directions, on the maps server.
class HttpRoutesApi implements RoutesApi {
  const HttpRoutesApi(this.server, this.unwantedRoads);

  final MapsServer server;

  /// Asked for each route, so that a new one during a trip avoids them too.
  final UnwantedRoads unwantedRoads;

  @override
  Future<List<TripRoute>> findRoutes(
    GeoPoint start,
    GeoPoint destination,
    TravelMode mode, {
    List<GeoPoint> via = const [],
  }) {
    final avoided = mode == TravelMode.drive ? unwantedRoads.kinds : const <RoadKind>{};
    final body = {
      'mode': mode.name,
      if (avoided.isNotEmpty) 'avoid': [for (final kind in avoided) kind.name],
      'stops': [
        for (final stop in [start, ...via, destination]) positionJson(stop),
      ],
    };
    return server.ask('/v1/routes', body, _readRoutes);
  }

  @override
  Future<RoadNews> findNews(TripRoute route, TravelMode mode) {
    final body = {
      'mode': mode.name,
      'steps': [for (final step in route.steps) _roadAndLine(step)],
    };
    return server.ask('/v1/routes/events', body, RoadNews.ofDrivenRoute);
  }

  /// Leaves out the turns and spoken words, which are most of a route.
  Map<String, Object?> _roadAndLine(Map<String, Object?> step) {
    return {
      'name': step['name'] ?? '',
      'ref': step['ref'] ?? '',
      'geometry': step['geometry'],
      'distance': step['distance'] ?? 0,
      'duration': step['duration'] ?? 0,
    };
  }

  List<TripRoute> _readRoutes(Map<String, Object?> answer) {
    final routes = answer['routes'] as List<Object?>;
    return [
      for (final (index, route) in routes.indexed)
        TripRoute.fromJson(route as Map<String, Object?>, news: RoadNews.fromAnswer(answer, index)),
    ];
  }
}
