import 'dart:math';

import 'models.dart';
import 'polyline.dart';
import 'routes_api.dart';

/// Less than the 50 meters at which the guide says that somebody left a route,
/// so that it doesn't say so again right away.
const _mostMetersBeside = 30.0;

/// More would be a crossing road, or the other direction.
const _mostDegreesApart = 60.0;
const _metersPerDegree = 111320;

/// Returns the rest of [route] for somebody who is on it, or null when they
/// aren't. [heading] is in degrees from north, and null when they stand still.
TripRoute? routeFromHere(TripRoute route, GeoPoint position, double? heading) {
  final legs = route.json['legs'] as List<Object?>? ?? const [];
  // With an added stop, nobody knows here if they passed it.
  if (legs.length != 1) return null;
  final steps = route.steps;
  int? nearestStep;
  var nearestMeters = _mostMetersBeside;
  for (final (index, step) in steps.indexed) {
    final road = decodePolyline(step['geometry'] as String);
    final meters = _metersBeside(road, position, heading);
    if (meters < nearestMeters) {
      nearestStep = index;
      nearestMeters = meters;
    }
  }
  if (nearestStep == null) return null;
  final leg = legs.single as Map<String, Object?>;
  return _routeOf(steps.sublist(nearestStep), leg, route.json['speed_limits']);
}

/// Makes a route of the last [steps] of [leg]. The road news say how far from
/// the start they are, so they stay behind.
TripRoute _routeOf(List<Map<String, Object?>> steps, Map<String, Object?> leg, Object? limits) {
  final points = <GeoPoint>[];
  num duration = 0;
  num distance = 0;
  for (final step in steps) {
    points.addAll(decodePolyline(step['geometry'] as String));
    duration += step['duration'] as num;
    distance += step['distance'] as num;
  }
  return TripRoute.fromJson({
    'duration': duration,
    'distance': distance,
    'geometry': encodePolyline(points),
    // They say how far from the end they are, so they still fit.
    'speed_limits': limits,
    'legs': [
      {...leg, 'duration': duration, 'distance': distance, 'steps': steps},
    ],
  });
}

/// How far [position] is from the closest part of [road] that goes the same way.
double _metersBeside(List<GeoPoint> road, GeoPoint position, double? heading) {
  var fewestMeters = double.infinity;
  for (var index = 0; index + 1 < road.length; index++) {
    final start = _metersFrom(position, road[index]);
    final end = _metersFrom(position, road[index + 1]);
    final way = end - start;
    if (way.magnitude == 0 || !_goesTheSameWay(way, heading)) continue;
    fewestMeters = min(fewestMeters, _metersToLine(start, way));
  }
  return fewestMeters;
}

/// How far to the east (x) and north (y) of [position] a point is, in meters.
Point<double> _metersFrom(GeoPoint position, GeoPoint point) {
  final metersPerDegreeEast = _metersPerDegree * cos(position.latitude * pi / 180);
  return Point(
    (point.longitude - position.longitude) * metersPerDegreeEast,
    (point.latitude - position.latitude) * _metersPerDegree,
  );
}

bool _goesTheSameWay(Point<double> way, double? heading) {
  if (heading == null) return true;
  final roadHeading = atan2(way.x, way.y) * 180 / pi;
  final difference = (roadHeading - heading).abs() % 360;
  return min(difference, 360 - difference) <= _mostDegreesApart;
}

/// How far the middle of the map is from a line that begins at [start].
double _metersToLine(Point<double> start, Point<double> way) {
  final partOfWay = -(start.x * way.x + start.y * way.y) / way.squaredDistanceTo(const Point(0, 0));
  final closest = start + way * partOfWay.clamp(0.0, 1.0);
  return closest.magnitude;
}
