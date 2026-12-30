import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/route_ahead.dart';

void main() {
  test('knows what is on the rest of a route', () {
    const route = [GeoPoint(41, -93.6), GeoPoint(41.1, -93.6), GeoPoint(41.1, -93.5)];
    const metersLeft = 15000.0;
    expect(isAheadOnRoute(route, metersLeft, const GeoPoint(41.1002, -93.55), 60), isTrue);
    expect(isAheadOnRoute(route, metersLeft, const GeoPoint(41.102, -93.55), 60), isFalse);
    // Less than the last part of the way is left, so the first part is behind.
    expect(isAheadOnRoute(route, 8000, const GeoPoint(41.05, -93.6), 60), isFalse);
  });

  test('the rest of a route starts at the person', () {
    // About 1.1 km between the points.
    final route = [for (var step = 0; step <= 10; step++) GeoPoint(41.5 + step / 100, -93.6)];
    const here = GeoPoint(41.575, -93.6);
    final ahead = routeAhead(route, here, 2800);
    expect(ahead.first, here);
    expect(
      [for (final point in ahead.skip(1)) point.latitude],
      [closeTo(41.58, 1e-9), closeTo(41.59, 1e-9), closeTo(41.6, 1e-9)],
    );
  });

  test('a long route has no more points than the server takes', () {
    final route = [for (var step = 0; step < 9000; step++) GeoPoint(41 + step / 9000, -93.6)];
    final ahead = routeAhead(route, route.first, 1e9);
    expect(ahead.length, lessThanOrEqualTo(1000));
    expect(ahead.last, route.last);
  });
}
