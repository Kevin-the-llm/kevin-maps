import 'package:flutter/foundation.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';

import 'maps_server.dart';
import 'models.dart';
import 'places_api.dart';

/// The person's lists as the app last saw them. Tells the screens of changes.
class MyPlaces extends ChangeNotifier {
  MyPlaces(this._api);

  final PlacesApi _api;
  PlaceLists _lists = const PlaceLists();
  bool _isClosed = false;

  /// Home and work first, and then the others in the order they were saved.
  List<SavedPlace> get saved {
    return [
      for (final label in PlaceLabel.values)
        for (final place in _lists.saved)
          if (place.label == label) place,
    ];
  }

  List<FoundPlace> get recent => _lists.recent;

  @override
  void dispose() {
    _isClosed = true;
    super.dispose();
  }

  /// Each of these returns why it did not work, or null.
  Future<String?> load() => _use(_api.read);

  Future<String?> save(FoundPlace place, PlaceLabel label) => _use(() => _api.save(place, label));

  Future<String?> remove(SavedPlace saved) => _use(() => _api.remove(saved.id));

  Future<String?> addRecent(FoundPlace place) => _use(() => _api.addRecent(place));

  Future<String?> clearRecent() => _use(_api.clearRecent);

  Future<String?> _use(Future<PlaceLists> Function() change) async {
    try {
      _lists = await change();
    } on NotHome {
      return "Can't reach home right now.";
    } on SignInAgain {
      return 'Your login ended. Search for something to sign in again.';
    } on ServerRefused catch (refusal) {
      return refusal.message;
    }
    if (!_isClosed) notifyListeners();
    return null;
  }
}
