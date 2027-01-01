import 'maps_server.dart';
import 'models.dart';
import 'routes_api.dart';
import 'search_api.dart';

/// The real search, on the maps server.
class HttpSearchApi implements SearchApi {
  const HttpSearchApi(this.server);

  final MapsServer server;

  @override
  Future<List<FoundPlace>> search(String text, GeoPoint center) {
    final body = {'text': text, 'latitude': center.latitude, 'longitude': center.longitude};
    return server.ask('/v1/search', body, _readResults);
  }

  @override
  Future<FoundPlace?> placeAt(GeoPoint point, String name) =>
      server.ask('/v1/places/at', {'name': name, ...positionJson(point)}, _readPlace);

  @override
  Future<List<PlaceAhead>> searchAlong(String text, List<GeoPoint> route, TravelMode mode) {
    final body = {
      'text': text,
      'mode': mode.name,
      'route': [for (final point in route) positionJson(point)],
    };
    return server.ask('/v1/search/along', body, _readPlacesAhead);
  }

  FoundPlace? _readPlace(Map<String, Object?> answer) {
    final place = answer['place'] as Map<String, Object?>?;
    return place == null ? null : FoundPlace.fromJson(place);
  }

  List<PlaceAhead> _readPlacesAhead(Map<String, Object?> answer) {
    final results = answer['results'] as List<Object?>;
    return [for (final result in results) PlaceAhead.fromJson(result as Map<String, Object?>)];
  }

  List<FoundPlace> _readResults(Map<String, Object?> answer) {
    final results = answer['results'] as List<Object?>;
    return [for (final result in results) FoundPlace.fromJson(result as Map<String, Object?>)];
  }
}
