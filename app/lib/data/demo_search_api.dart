import 'models.dart';
import 'opening_hours.dart';
import 'routes_api.dart';
import 'search_api.dart';

/// The demo's search: a few made-up places, and no server.
class DemoSearchApi implements SearchApi {
  const DemoSearchApi();

  /// From 6 in the morning to 9 at night.
  static const _day = [(360, 1260)];
  static const _everyDay = OpeningHours([_day, _day, _day, _day, _day, _day, _day]);

  static const _places = [
    FoundPlace(
      name: 'Cedar Creek Coffee',
      categoryName: 'Coffee shop',
      address: '512 Elm Street',
      city: 'Des Moines',
      state: 'IA',
      point: GeoPoint(41.5905, -93.6110),
      distanceKm: 1.3,
      phone: '+15155550123',
      website: 'https://example.com',
      hours: _everyDay,
    ),
    FoundPlace(
      name: 'Prairie Roasters',
      categoryName: 'Coffee shop',
      address: '90 Main Street',
      city: 'Des Moines',
      state: 'IA',
      point: GeoPoint(41.5790, -93.6405),
      distanceKm: 1.8,
    ),
    FoundPlace(
      name: 'The Corner Bakery House',
      categoryName: 'Bakery',
      address: '731 Oak Street',
      city: 'West Des Moines',
      state: 'IA',
      point: GeoPoint(41.5772, -93.7113),
      distanceKm: 9.7,
    ),
    FoundPlace(
      name: 'Riverside Gas',
      categoryName: 'Gas station',
      address: '1200 River Road',
      city: 'Ankeny',
      state: 'IA',
      point: GeoPoint(41.7297, -93.5777),
      distanceKm: 18.2,
    ),
  ];

  @override
  Future<List<FoundPlace>> search(String text, GeoPoint center) async {
    final words = text.toLowerCase();
    return _places.where((place) => _searchedText(place).contains(words)).toList();
  }

  @override
  Future<FoundPlace?> placeAt(GeoPoint point, String name) async {
    for (final place in _places) {
      if (place.name == name) return place;
    }
    return null;
  }

  @override
  Future<List<PlaceAhead>> searchAlong(String text, List<GeoPoint> route, TravelMode mode) async {
    final places = await search(text, route.first);
    return [
      for (final place in places.take(3))
        PlaceAhead(place: place, addedTime: const Duration(minutes: 2)),
    ];
  }

  String _searchedText(FoundPlace place) =>
      '${place.name} ${place.categoryName} ${place.address} ${place.city}'.toLowerCase();
}
