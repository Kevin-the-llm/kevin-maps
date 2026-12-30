// Follows a route with the phone's own guide, on a test phone that stands at the
// start of the route. scripts/qa-phone.sh puts it there and runs this test.
//
// The tests in test/ use a made-up guide, so only this one sees that the phone
// can read the server's routes.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kevinmaps/data/phone_trip_guide.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/data/trip_guide.dart';

import 'short_route.dart';

const _timeout = Duration(seconds: 60);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the phone follows a route from the server', (tester) async {
    final route = TripRoute.fromJson(jsonDecode(shortRouteJson) as Map<String, dynamic>);
    const guide = PhoneTripGuide();
    final updates = guide.updates.asBroadcastStream();

    final firstOnTheWay = updates.firstWhere((update) => update.phase == TripPhase.going);
    await guide.start(route);
    final update = await firstOnTheWay.timeout(_timeout);
    expect(update.isOffRoute, isFalse);
    expect(update.position!.latitude, closeTo(startLatitude, 0.001));
    expect(update.position!.longitude, closeTo(startLongitude, 0.001));
    expect(update.metersLeft, closeTo(route.distanceKm * 1000, 50));
    expect(update.turn, isNotNull);

    final end = updates.firstWhere((update) => update.phase == TripPhase.stopped);
    await guide.stop();
    await end.timeout(_timeout);

    // Android ended the whole app when a trip stopped right after its start.
    await guide.start(route);
    await guide.stop();
    final goingAgain = updates.firstWhere((update) => update.phase == TripPhase.going);
    await guide.start(route);
    await goingAgain.timeout(_timeout);
    await guide.stop();
  }, timeout: const Timeout(Duration(minutes: 5)));
}
