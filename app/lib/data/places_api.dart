import 'models.dart';

/// What a saved place is to the person. There is one home and one work.
enum PlaceLabel { home, work, other }

/// A place that the person saved.
class SavedPlace {
  const SavedPlace({required this.id, required this.label, required this.place});

  /// Reads a saved place as the server sends it.
  SavedPlace.fromJson(Map<String, Object?> json)
    : id = json['id'] as String,
      label = _readLabel(json['label'] as String),
      place = FoundPlace.fromJson(json);

  final String id;
  final PlaceLabel label;
  final FoundPlace place;

  /// What the person calls it.
  String get title {
    return switch (label) {
      PlaceLabel.home => 'Home',
      PlaceLabel.work => 'Work',
      PlaceLabel.other => place.name,
    };
  }

  static PlaceLabel _readLabel(String text) {
    return switch (text) {
      'home' => PlaceLabel.home,
      'work' => PlaceLabel.work,
      _ => PlaceLabel.other,
    };
  }
}

/// Everything that the server keeps for one person.
class PlaceLists {
  const PlaceLists({this.saved = const [], this.recent = const []});

  /// Reads the lists as the server sends them.
  PlaceLists.fromJson(Map<String, Object?> json)
    : saved = [
        for (final place in json['saved'] as List<Object?>)
          SavedPlace.fromJson(place as Map<String, Object?>),
      ],
      recent = [
        for (final place in json['recent'] as List<Object?>)
          FoundPlace.fromJson(place as Map<String, Object?>),
      ];

  final List<SavedPlace> saved;

  /// The places of the last searches, the newest first.
  final List<FoundPlace> recent;
}

/// Keeps saved places and recent searches. Each change returns the new lists.
/// Throws ServerRefused, or NotHome when the server can't be reached.
abstract class PlacesApi {
  Future<PlaceLists> read();
  Future<PlaceLists> save(FoundPlace place, PlaceLabel label);
  Future<PlaceLists> remove(String id);
  Future<PlaceLists> addRecent(FoundPlace place);
  Future<PlaceLists> clearRecent();
}
