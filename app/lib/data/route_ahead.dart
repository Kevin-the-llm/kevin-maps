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

/// Says whether [place] is on the rest of a route, or within [nearMeters] of it.
bool isAheadOnRoute(List<GeoPoint> route, double metersLeft, GeoPoint place, double nearMeters) {
  var metersFromEnd = 0.0;
  for (var index = route.length - 1; index > 0 && metersFromEnd < metersLeft; index--) {
    final start = route[index - 1];
    final end = route[index];
    if (_metersToRoad(place, start, end) <= nearMeters) return true;
    metersFromEnd += _metersBetween(start, end);
  }
  return false;
}

/// The distance from [place] to the straight road between two points.
double _metersToRoad(GeoPoint place, GeoPoint start, GeoPoint end) {
  final eastScale = cos(start.latitude * pi / 180);
  final roadNorth = end.latitude - start.latitude;
  final roadEast = (end.longitude - start.longitude) * eastScale;
  final placeNorth = place.latitude - start.latitude;
  final placeEast = (place.longitude - start.longitude) * eastScale;
  final lengthSquared = roadNorth * roadNorth + roadEast * roadEast;
  if (lengthSquared == 0) return _metersBetween(place, start);
  // How far along the road the nearest point is, from 0 to 1.
  final along = (placeNorth * roadNorth + placeEast * roadEast) / lengthSquared;
  final part = along.clamp(0.0, 1.0);
  final nearest = GeoPoint(
    start.latitude + roadNorth * part,
    start.longitude + (end.longitude - start.longitude) * part,
  );
  return _metersBetween(place, nearest);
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

/// How far a stretch goes back into the one before it, so that a place close to
/// where they meet is ahead in one of them.
const _overlapMeters = 1000;

/// A part of a route, and how far before the end of the route it starts.
class RouteStretch {
  const RouteStretch(this.points, this.metersFromEnd);

  final List<GeoPoint> points;
  final double metersFromEnd;
}

/// Cuts a route into stretches of about [stretchMeters], in the order of the trip.
List<RouteStretch> routeStretches(List<GeoPoint> route, double stretchMeters) {
  final metersFromEnd = _metersFromEnd(route);
  final stretches = <RouteStretch>[];
  var start = 0;
  while (start < route.length - 1) {
    var end = start + 1;
    while (end < route.length - 1 && metersFromEnd[start] - metersFromEnd[end] < stretchMeters) {
      end++;
    }
    stretches.add(RouteStretch(_thinnedOut(route.sublist(start, end + 1)), metersFromEnd[start]));
    if (end == route.length - 1) break;
    var nextStart = end;
    while (nextStart > start + 1 &&
        metersFromEnd[nextStart] - metersFromEnd[end] < _overlapMeters) {
      nextStart--;
    }
    start = nextStart;
  }
  return stretches;
}

/// Lists how far before the end of the route each of its points is.
List<double> _metersFromEnd(List<GeoPoint> route) {
  final distances = List.filled(route.length, 0.0);
  for (var index = route.length - 2; index >= 0; index--) {
    distances[index] = distances[index + 1] + _metersBetween(route[index], route[index + 1]);
  }
  return distances;
}
