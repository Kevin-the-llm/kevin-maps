import 'dart:convert';
import 'dart:math';

import 'models.dart';

/// How far from the route the saved map has to reach. The driving screen shows
/// about this much around the person.
const _metersAround = 700;
const _metersPerDegree = 111320;

/// Where the phone keeps [tripMapStyle]. The server has no such file.
String tripMapStyleAddress(String serverAddress) => '$serverAddress/v1/map/trip-style.json';

/// The smallest map style, which only says where the tiles are. The tiles'
/// address has to be the one in assets/map/, or the map doesn't find the saved ones.
String tripMapStyle(String serverAddress) {
  return jsonEncode({
    'version': 8,
    'sources': {
      'map': {
        'type': 'vector',
        'tiles': ['$serverAddress/v1/map/tiles/{z}/{x}/{y}'],
        'minzoom': 0,
        'maxzoom': 15,
      },
    },
    'layers': <Object?>[],
  });
}

/// Returns each route and copies of it to the north, south, east and west, as a
/// GeoJSON MultiLineString. The phone saves every tile that one of them crosses.
String linesAroundRoutes(List<List<GeoPoint>> routes) {
  final lines = [for (final route in routes) ..._linesAroundRoute(route)];
  return jsonEncode({'type': 'MultiLineString', 'coordinates': lines});
}

List<List<List<double>>> _linesAroundRoute(List<GeoPoint> route) {
  const north = _metersAround / _metersPerDegree;
  // A degree to the east is shorter than one to the north.
  final east = north / cos(route.first.latitude * pi / 180);
  return [
    _shifted(route, 0, 0),
    _shifted(route, north, 0),
    _shifted(route, -north, 0),
    _shifted(route, 0, east),
    _shifted(route, 0, -east),
  ];
}

List<List<double>> _shifted(List<GeoPoint> route, double north, double east) {
  return [
    for (final point in route) [point.longitude + east, point.latitude + north],
  ];
}
