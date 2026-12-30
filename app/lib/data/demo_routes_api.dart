import 'models.dart';
import 'road_news.dart';
import 'routes_api.dart';

/// The demo's directions: made-up ways around one corner, and no server.
class DemoRoutesApi implements RoutesApi {
  const DemoRoutesApi();

  @override
  Future<List<TripRoute>> findRoutes(
    GeoPoint start,
    GeoPoint destination,
    TravelMode mode, {
    List<GeoPoint> via = const [],
  }) async {
    return [
      TripRoute(
        duration: _duration(mode),
        distanceKm: 3.2,
        roads: 'Elm Street',
        points: [start, GeoPoint(destination.latitude, start.longitude), destination],
      ),
      TripRoute(
        duration: _duration(mode) + const Duration(minutes: 4),
        distanceKm: 3.6,
        roads: 'Grand Avenue',
        points: [start, GeoPoint(start.latitude, destination.longitude), destination],
      ),
    ];
  }

  @override
  Future<RoadNews> findNews(TripRoute route, TravelMode mode) async => const RoadNews();

  Duration _duration(TravelMode mode) {
    return switch (mode) {
      TravelMode.drive => const Duration(minutes: 7),
      TravelMode.walk => const Duration(minutes: 41),
      TravelMode.cycle => const Duration(minutes: 13),
    };
  }
}
