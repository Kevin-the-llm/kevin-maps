import 'models.dart';
import 'search_api.dart';

/// The demo's search: a few made-up places, and no server.
class DemoSearchApi implements SearchApi {
  const DemoSearchApi();

  static const _places = [
    FoundPlace(
      name: 'Cedar Creek Coffee',
      categoryName: 'Coffee shop',
      address: '512 Elm Street',
      city: 'Des Moines',
      state: 'IA',
      distanceKm: 1.3,
    ),
    FoundPlace(
      name: 'Prairie Roasters',
      categoryName: 'Coffee shop',
      address: '90 Main Street',
      city: 'Des Moines',
      state: 'IA',
      distanceKm: 1.8,
    ),
    FoundPlace(
      name: 'The Corner Bakery House',
      categoryName: 'Bakery',
      address: '731 Oak Street',
      city: 'West Des Moines',
      state: 'IA',
      distanceKm: 9.7,
    ),
    FoundPlace(
      name: 'Riverside Gas',
      categoryName: 'Gas station',
      address: '1200 River Road',
      city: 'Ankeny',
      state: 'IA',
      distanceKm: 18.2,
    ),
  ];

  @override
  Future<List<FoundPlace>> search(String text, SearchCenter center) async {
    final words = text.toLowerCase();
    return _places.where((place) => _searchedText(place).contains(words)).toList();
  }

  String _searchedText(FoundPlace place) =>
      '${place.name} ${place.categoryName} ${place.address} ${place.city}'.toLowerCase();
}
