import 'models.dart';
import 'routes_api.dart';

/// Finds places and addresses.
abstract class SearchApi {
  /// Returns the best results for [text], seen from [center]. Throws
  /// ServerRefused, or NotHome when the server can't be reached.
  Future<List<FoundPlace>> search(String text, GeoPoint center);

  /// Returns what is at [point]: the place called [name], else the nearest
  /// address, or null. The [name] is empty for a spot without one on the map.
  Future<FoundPlace?> placeAt(GeoPoint point, String name);

  /// Returns up to three places near [route], in the order the trip reaches
  /// them. The route starts where the person is.
  Future<List<PlaceAhead>> searchAlong(String text, List<GeoPoint> route, TravelMode mode);
}
