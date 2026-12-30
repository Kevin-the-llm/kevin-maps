/// A place on the map that a search looks around.
class SearchCenter {
  const SearchCenter({required this.name, required this.latitude, required this.longitude});

  final String name;
  final double latitude;
  final double longitude;
}

/// Where a search looks until the app has a map and knows where the person is.
const downtownDesMoines = SearchCenter(
  name: 'downtown Des Moines',
  latitude: 41.5868,
  longitude: -93.625,
);

/// One result of a search: a named place or an address.
class FoundPlace {
  const FoundPlace({
    required this.name,
    required this.categoryName,
    required this.address,
    required this.city,
    required this.state,
    required this.distanceKm,
    this.isAddress = false,
  });

  /// Reads a result as the server sends it.
  FoundPlace.fromJson(Map<String, Object?> json)
    : name = json['name'] as String,
      categoryName = json['category_name'] as String,
      address = json['address'] as String,
      city = json['city'] as String,
      state = json['state'] as String,
      distanceKm = (json['distance_km'] as num).toDouble(),
      isAddress = json['kind'] == 'address';

  final String name;

  /// What kind of place it is, like "Coffee shop". Empty for an address.
  final String categoryName;
  final String address;
  final String city;
  final String state;
  final double distanceKm;

  /// An address has its street as its name.
  final bool isAddress;
}
