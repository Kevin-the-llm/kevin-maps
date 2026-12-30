import 'maps_server.dart';
import 'models.dart';
import 'routes_api.dart';

/// The real directions, on the maps server.
class HttpRoutesApi implements RoutesApi {
  const HttpRoutesApi(this.server);

  final MapsServer server;

  @override
  Future<List<TripRoute>> findRoutes(GeoPoint start, GeoPoint destination, TravelMode mode) {
    final body = {
      'mode': mode.name,
      'stops': [_stop(start), _stop(destination)],
    };
    return server.ask('/v1/routes', body, _readRoutes);
  }

  Map<String, double> _stop(GeoPoint point) => {
    'latitude': point.latitude,
    'longitude': point.longitude,
  };

  List<TripRoute> _readRoutes(Map<String, Object?> answer) {
    final routes = answer['routes'] as List<Object?>;
    return [for (final route in routes) TripRoute.fromJson(route as Map<String, Object?>)];
  }
}
