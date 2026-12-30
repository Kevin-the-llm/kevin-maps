import 'maps_server.dart';
import 'models.dart';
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

  List<FoundPlace> _readResults(Map<String, Object?> answer) {
    final results = answer['results'] as List<Object?>;
    return [for (final result in results) FoundPlace.fromJson(result as Map<String, Object?>)];
  }
}
