// Follows a route with the phone's own guide, on a test phone that stands at the
// start of the route. scripts/qa-phone.sh puts it there and runs this test.
//
// The tests in test/ use a made-up guide, so only this one sees that the phone
// can read the server's routes.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kevinmaps/data/phone_trip_guide.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/data/trip_guide.dart';

import 'short_route.dart';

const _timeout = Duration(seconds: 60);

/// Where MapLibre keeps every tile on the phone.
final _savedTiles = File('/data/data/io.github.kevin_the_llm.kevinmaps/files/mbgl-offline.db');

/// Much more than the file takes without a tile, and much less than with the
/// tiles of a route.
const _bytesWithTiles = 500000;

/// Bytes that can't be made smaller, so the size of the file shows the tiles.
final _tile = List.generate(100000, (_) => Random().nextInt(256));

bool _hasSavedTiles() => _savedTiles.existsSync() && _savedTiles.lengthSync() > _bytesWithTiles;

Future<void> _waitUntil(bool Function() isTrue) async {
  final giveUpAt = DateTime.now().add(_timeout);
  while (!isTrue()) {
    if (DateTime.now().isAfter(giveUpAt)) fail('It took too long.');
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the phone follows a route from the server', (tester) async {
    final route = TripRoute.fromJson(jsonDecode(shortRouteJson) as Map<String, dynamic>);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final detailedTile = Completer<void>();
    server.listen((request) {
      if (request.uri.path.startsWith('/v1/map/tiles/15/') && !detailedTile.isCompleted) {
        detailedTile.complete();
      }
      request.response.add(_tile);
      unawaited(request.response.close());
    });
    final guide = PhoneTripGuide('http://127.0.0.1:${server.port}');
    final updates = guide.updates.asBroadcastStream();

    final firstOnTheWay = updates.firstWhere((update) => update.phase == TripPhase.going);
    await guide.saveMap([route]);
    await guide.start(route);
    final update = await firstOnTheWay.timeout(_timeout);
    expect(update.isOffRoute, isFalse);
    expect(update.position!.latitude, closeTo(startLatitude, 0.001));
    expect(update.position!.longitude, closeTo(startLongitude, 0.001));
    expect(update.metersLeft, closeTo(route.distanceKm * 1000, 50));
    expect(update.turn, isNotNull);
    expect(route.speedLimitAt(update.metersLeft), 25);
    // No map is open here, so only the saving asks for tiles.
    await detailedTile.future.timeout(_timeout);
    await _waitUntil(_hasSavedTiles);

    final end = updates.firstWhere((update) => update.phase == TripPhase.stopped);
    await guide.stop();
    await end.timeout(_timeout);
    // The tiles show where the person went.
    await _waitUntil(() => !_hasSavedTiles());

    // Android ended the whole app when a trip stopped right after its start.
    await guide.start(route);
    await guide.stop();
    final goingAgain = updates.firstWhere((update) => update.phase == TripPhase.going);
    await guide.start(route);
    await goingAgain.timeout(_timeout);
    await guide.stop();
  }, timeout: const Timeout(Duration(minutes: 5)));
}
