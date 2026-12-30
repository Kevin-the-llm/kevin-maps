import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/http_routes_api.dart';
import 'package:kevinmaps/data/maps_server.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/polyline.dart';
import 'package:kevinmaps/data/routes_api.dart';

import 'fake_server.dart';

const _start = GeoPoint(41.59, -93.61);
const _destination = GeoPoint(42.03, -93.63);

void main() {
  test('reads a road shape as Valhalla packs it', () {
    // Valhalla's own valhalla.utils.decode_polyline reads this text the same way.
    final points = decodePolyline('gmninAn~ppqDxNqEimsYhpdA');
    expect(
      [for (final point in points) (point.latitude, point.longitude)],
      [(41.5905, -93.611), (41.590247, -93.610895), (42.0267, -93.6465)],
    );
    expect(decodePolyline(''), isEmpty);
  });

  test('asks for the trip in the body, and reads the routes', () async {
    final http = FakeHttp(
      200,
      jsonEncode({
        'routes': [
          {
            'duration': 2305.784,
            'distance': 58656.996,
            'geometry': '',
            'legs': [
              {'summary': 'I 235 East, I 35 North'},
              {'summary': ''},
            ],
          },
        ],
      }),
    );
    final api = HttpRoutesApi(serverWith(http));
    final routes = await api.findRoutes(_start, _destination, TravelMode.cycle);
    expect(http.url.toString(), 'https://maps.example/v1/routes');
    expect(jsonDecode(http.body), {
      'mode': 'cycle',
      'stops': [
        {'latitude': 41.59, 'longitude': -93.61},
        {'latitude': 42.03, 'longitude': -93.63},
      ],
    });
    expect(routes.single.duration, const Duration(seconds: 2306));
    expect(routes.single.distanceKm, closeTo(58.66, 0.01));
    expect(routes.single.roads, 'I 235 East, I 35 North');
  });

  test("no way there has the server's words", () async {
    final api = HttpRoutesApi(serverWith(FakeHttp(404, '{"error": "No way there on this map."}')));
    await expectLater(
      api.findRoutes(_start, _destination, TravelMode.drive),
      throwsA(isA<ServerRefused>()),
    );
  });
}
