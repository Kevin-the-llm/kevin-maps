import 'maps_server.dart';
import 'models.dart';
import 'places_api.dart';

/// The real lists, encrypted on the maps server.
class HttpPlacesApi implements PlacesApi {
  const HttpPlacesApi(this.server);

  final MapsServer server;

  @override
  Future<PlaceLists> read() => server.load('/v1/places', PlaceLists.fromJson);

  @override
  Future<PlaceLists> save(FoundPlace place, PlaceLabel label) {
    final body = {...place.toJson(), 'label': label == PlaceLabel.other ? '' : label.name};
    return server.ask('/v1/places/saved', body, PlaceLists.fromJson);
  }

  @override
  Future<PlaceLists> remove(String id) =>
      server.ask('/v1/places/saved/remove', {'id': id}, PlaceLists.fromJson);

  @override
  Future<PlaceLists> addRecent(FoundPlace place) =>
      server.ask('/v1/places/recent', place.toJson(), PlaceLists.fromJson);

  @override
  Future<PlaceLists> clearRecent() =>
      server.ask('/v1/places/recent/clear', const {}, PlaceLists.fromJson);
}
