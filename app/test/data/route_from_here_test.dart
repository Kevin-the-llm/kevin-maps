import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/route_from_here.dart';
import 'package:kevinmaps/data/routes_api.dart';

import '../../integration_test/short_route.dart';

/// Halfway down East 4th Street, the second of the route's two streets.
const onEast4thStreet = GeoPoint(41.58804, -93.61214);

/// Down that street, which is where the route goes.
const _south = 165.0;

TripRoute readShortRoute() =>
    TripRoute.fromJson(jsonDecode(shortRouteJson) as Map<String, Object?>);

void main() {
  test('the rest of a route begins at the street of the person', () {
    final route = readShortRoute();
    final rest = routeFromHere(route, onEast4thStreet, _south)!;
    expect(rest.steps, route.steps.sublist(1));
    expect(rest.points.last.isSameAs(route.points.last), isTrue);
    expect(rest.stops.single.isSameAs(route.stops.single), isTrue);
    expect(rest.distanceKm, closeTo(0.057, 0.002));
    expect(rest.duration, lessThan(const Duration(seconds: 20)));
    expect(rest.speedLimitAt(50), 25);
  });

  test('a person at the start gets the whole route', () {
    final route = readShortRoute();
    final rest = routeFromHere(route, const GeoPoint(startLatitude, startLongitude), null)!;
    expect(rest.steps, route.steps);
    expect(rest.distanceKm, closeTo(route.distanceKm, 0.001));
  });

  test('a person beside the route or against it is not on it', () {
    final route = readShortRoute();
    expect(routeFromHere(route, onEast4thStreet, _south - 180), isNull);
    expect(routeFromHere(route, const GeoPoint(41.58804, -93.6114), _south), isNull);
  });
}
