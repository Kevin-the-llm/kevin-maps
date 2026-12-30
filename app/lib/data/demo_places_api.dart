import 'models.dart';
import 'places_api.dart';

/// The demo's lists: gone when the app closes, and no server.
class DemoPlacesApi implements PlacesApi {
  final _saved = <SavedPlace>[];
  final _recent = <FoundPlace>[];
  int _nextId = 1;

  PlaceLists get _lists => PlaceLists(saved: [..._saved], recent: [..._recent]);

  @override
  Future<PlaceLists> read() async => _lists;

  @override
  Future<PlaceLists> save(FoundPlace place, PlaceLabel label) async {
    if (label != PlaceLabel.other) _saved.removeWhere((saved) => saved.label == label);
    _saved.add(SavedPlace(id: '${_nextId++}', label: label, place: place));
    return _lists;
  }

  @override
  Future<PlaceLists> remove(String id) async {
    _saved.removeWhere((saved) => saved.id == id);
    return _lists;
  }

  @override
  Future<PlaceLists> addRecent(FoundPlace place) async {
    _recent
      ..remove(place)
      ..insert(0, place);
    return _lists;
  }

  @override
  Future<PlaceLists> clearRecent() async {
    _recent.clear();
    return _lists;
  }
}
