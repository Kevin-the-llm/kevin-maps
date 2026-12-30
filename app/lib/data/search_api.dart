import 'models.dart';

/// Finds places and addresses.
abstract class SearchApi {
  /// Returns the best results for [text], seen from [center]. Throws
  /// ServerRefused, or NotHome when the server can't be reached.
  Future<List<FoundPlace>> search(String text, GeoPoint center);
}
