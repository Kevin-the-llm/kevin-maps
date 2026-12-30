import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/route_ahead.dart';

void main() {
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
