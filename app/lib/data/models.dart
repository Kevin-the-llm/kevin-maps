import 'opening_hours.dart';

/// A point on the earth.
class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  bool isSameAs(GeoPoint other) => latitude == other.latitude && longitude == other.longitude;
}

/// Writes a point as the server reads it.
Map<String, double> positionJson(GeoPoint point) => {
  'latitude': point.latitude,
  'longitude': point.longitude,
};

/// Reads a point as the server writes it.
GeoPoint readPosition(Map<String, Object?> json) =>
    GeoPoint((json['latitude'] as num).toDouble(), (json['longitude'] as num).toDouble());

/// Where the map opens until the app knows where the person is.
const downtownDesMoines = GeoPoint(41.5868, -93.625);

/// One result of a search: a named place or an address.
class FoundPlace {
  const FoundPlace({
    required this.name,
    required this.categoryName,
    required this.address,
    required this.city,
    required this.state,
    required this.point,
    required this.distanceKm,
    this.phone = '',
    this.website = '',
    this.isAddress = false,
    this.hours,
  });

  /// Reads a result as the server sends it.
  FoundPlace.fromJson(Map<String, Object?> json)
    : name = json['name'] as String,
      categoryName = json['category_name'] as String,
      address = json['address'] as String,
      city = json['city'] as String,
      state = json['state'] as String,
      phone = json['phone'] as String,
      website = json['website'] as String,
      point = readPosition(json),
      // A saved place has none: it depends on where the person is.
      distanceKm = (json['distance_km'] as num? ?? 0).toDouble(),
      isAddress = json['kind'] == 'address',
      hours = OpeningHours.fromJson(json['hours']);

  final String name;

  /// What kind of place it is, like "Coffee shop". Empty for an address.
  final String categoryName;
  final String address;
  final String city;
  final String state;
  final GeoPoint point;
  final double distanceKm;

  /// Empty when nobody knows it.
  final String phone;

  /// Empty when nobody knows it.
  final String website;

  /// An address has its street as its name.
  final bool isAddress;

  /// Null when nobody knows them. A saved place has none, because they change.
  final OpeningHours? hours;

  /// The same place, seen from somewhere else.
  FoundPlace withDistance(double newDistanceKm) {
    return FoundPlace(
      name: name,
      categoryName: categoryName,
      address: address,
      city: city,
      state: state,
      point: point,
      distanceKm: newDistanceKm,
      phone: phone,
      website: website,
      isAddress: isAddress,
      hours: hours,
    );
  }

  /// The same place under the person's own name for it.
  FoundPlace named(String ownName) {
    return FoundPlace(
      name: ownName,
      categoryName: categoryName,
      address: address,
      city: city,
      state: state,
      point: point,
      distanceKm: distanceKm,
      phone: phone,
      website: website,
      // The address is no longer the name, so it shows below it.
      isAddress: isAddress && ownName == name,
      hours: hours,
    );
  }

  /// This address for a spot near it. The spot keeps its own [spotName], if it
  /// has one.
  FoundPlace seenAt(GeoPoint spot, String spotName) {
    return FoundPlace(
      name: spotName.isEmpty ? name : spotName,
      categoryName: categoryName,
      address: address,
      city: city,
      state: state,
      point: spot,
      distanceKm: distanceKm,
      isAddress: spotName.isEmpty,
    );
  }

  /// Writes the place as the server keeps it.
  Map<String, Object?> toJson() => {
    'kind': isAddress ? 'address' : 'place',
    'name': name,
    'category_name': categoryName,
    'address': address,
    'city': city,
    'state': state,
    'postcode': '',
    'phone': phone,
    'website': website,
    ...positionJson(point),
  };

  /// Its street, city and state, without the parts that nobody knows.
  String get whereText {
    final parts = [address, city, state];
    // An address already has its street as its name.
    if (isAddress) parts.removeAt(0);
    return parts.where((part) => part.isNotEmpty).join(', ');
  }
}

/// A place near the rest of a trip. Its distance is the way along the route.
class PlaceAhead {
  const PlaceAhead({required this.place, required this.addedTime});

  /// Reads a result as the server sends it.
  PlaceAhead.fromJson(Map<String, Object?> json)
    : place = FoundPlace.fromJson(json),
      addedTime = Duration(seconds: json['added_seconds'] as int);

  final FoundPlace place;

  /// How much longer the trip takes with a stop there.
  final Duration addedTime;

  /// The same place, seen from somewhere else on the route.
  PlaceAhead withDistance(double distanceKm) =>
      PlaceAhead(place: place.withDistance(distanceKm), addedTime: addedTime);
}
