import 'models.dart';

/// The server answered that it can't do this. [message] is for the person.
class SearchRefused implements Exception {
  const SearchRefused(this.message);

  final String message;
}

/// Finds places and addresses.
abstract class SearchApi {
  /// Returns the best results for [text], seen from [center]. Throws
  /// [SearchRefused], or NotHome when the server can't be reached.
  Future<List<FoundPlace>> search(String text, SearchCenter center);
}
