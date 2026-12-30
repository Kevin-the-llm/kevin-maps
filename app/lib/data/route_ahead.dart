import 'dart:math';

import 'models.dart';

/// The most points that the server takes.
const _mostPoints = 1000;
const _metersPerDegree = 111320;

/// Returns the rest of a route from [position] on, given how much of it is left.
/// Leaves out points of a long route, so that the server takes it.
List<GeoPoint> routeAhead(List<GeoPoint> route, GeoPoint position, double metersLeft) {
  final pointsAhead = <GeoPoint>[];
  var metersFromEnd = 0.0;
  // From the end back, because only the way that is left is known.
  for (var index = route.length - 1; index >= 0; index--) {
    final point = route[index];
    if (pointsAhead.isNotEmpty) metersFromEnd += _metersBetween(point, pointsAhead.last);
    if (metersFromEnd >= metersLeft) break;
    pointsAhead.add(point);
  }
  return [position, ..._thinnedOut(pointsAhead).reversed];
}

/// Keeps every second, third, or later point, always with the first one.
List<GeoPoint> _thinnedOut(List<GeoPoint> points) {
  final step = max(1, (points.length / (_mostPoints - 1)).ceil());
  return [for (var index = 0; index < points.length; index += step) points[index]];
}

/// The distance in a straight line, good enough between the points of a road.
double _metersBetween(GeoPoint start, GeoPoint end) {
  final north = end.latitude - start.latitude;
  final east = (end.longitude - start.longitude) * cos(start.latitude * pi / 180);
  return sqrt(north * north + east * east) * _metersPerDegree;
}
