import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/demo_routes_api.dart';
import 'package:kevinmaps/data/demo_search_api.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/ongoing_trip.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/data/trips.dart';

import '../ui/trip_screen_test.dart' show FakeTripGuide;

const _here = GeoPoint(41.59, -93.61);
const _there = GeoPoint(42.03, -93.63);

class _BrokenTripGuide extends FakeTripGuide {
  @override
  Future<void> start(TripRoute route) async => throw MissingPluginException();
}

Future<OngoingTrip> _makeTrip(FakeTripGuide guide) async {
  addTearDown(guide.sent.close);
  final routes = await const DemoRoutesApi().findRoutes(_here, _there, TravelMode.drive);
  return OngoingTrip(
    guide: guide,
    searchApi: const DemoSearchApi(),
    routesApi: const DemoRoutesApi(),
    route: routes.first,
    destination: const TripEnd(name: 'Ames', point: _there),
    mode: TravelMode.drive,
  );
}

void main() {
  test('a trip can start after one that broke', () async {
    final trips = Trips();
    final brokenGuide = _BrokenTripGuide();
    final brokenTrip = await _makeTrip(brokenGuide);
    await expectLater(trips.start(brokenTrip), throwsA(isA<MissingPluginException>()));
    expect(brokenGuide.sent.hasListener, isFalse);

    final trip = await _makeTrip(FakeTripGuide());
    expect(await trips.start(trip), isNull);
    expect(trips.current, trip);
    trips.end();
  });
}
