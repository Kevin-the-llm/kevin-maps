import 'maps_server.dart';
import 'models.dart';
import 'routes_api.dart';

/// The real directions, on the maps server.
class HttpRoutesApi implements RoutesApi {
  const HttpRoutesApi(this.server);

  final MapsServer server;

  @override
  Future<List<TripRoute>> findRoutes(
    GeoPoint start,
    GeoPoint destination,
    TravelMode mode, {
    List<GeoPoint> via = const [],
  }) {
    final body = {
      'mode': mode.name,
      'stops': [
        for (final stop in [start, ...via, destination]) positionJson(stop),
      ],
    };
    return server.ask('/v1/routes', body, _readRoutes);
  }

  List<TripRoute> _readRoutes(Map<String, Object?> answer) {
    final routes = answer['routes'] as List<Object?>;
    return [for (final route in routes) TripRoute.fromJson(route as Map<String, Object?>)];
  }
}
