import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/http_routes_api.dart';
import 'package:kevinmaps/data/maps_server.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/polyline.dart';
import 'package:kevinmaps/data/road_news.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/data/unwanted_roads.dart';

import 'fake_server.dart';
import 'memory_kept_values.dart';

const _start = GeoPoint(41.59, -93.61);
const _destination = GeoPoint(42.03, -93.63);

const _ankeny = GeoPoint(41.73, -93.6);

/// A leg as Valhalla writes it, with only its last step.
Map<String, Object> _legTo(GeoPoint end, String summary) {
  final arrival = {
    'maneuver': {
      'location': [end.longitude, end.latitude],
    },
  };
  return {
    'summary': summary,
    'steps': [arrival],
  };
}

void main() {
  test('reads a road shape as Valhalla packs it', () {
    // Valhalla's own valhalla.utils.decode_polyline reads this text the same way.
    final points = decodePolyline('gmninAn~ppqDxNqEimsYhpdA');
    expect(
      [for (final point in points) (point.latitude, point.longitude)],
      [(41.5905, -93.611), (41.590247, -93.610895), (42.0267, -93.6465)],
    );
    expect(encodePolyline(points), 'gmninAn~ppqDxNqEimsYhpdA');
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
            'legs': [_legTo(_ankeny, 'I 235 East, I 35 North'), _legTo(_destination, '')],
          },
        ],
        'knows_events': true,
        'avoided': [
          {
            'kind': 'closed',
            'road': 'Union Rd',
            'summary': 'Closed',
            'latitude': 41.7,
            'longitude': -93.6,
            'km_ahead': 9,
          },
        ],
        'events': [
          [
            {
              'kind': 'roadwork',
              'road': 'I-35',
              'summary': 'Road Construction',
              'latitude': 41.8,
              'longitude': -93.6,
              'km_ahead': 20.5,
            },
            {
              'kind': 'slow',
              'road': 'I-35',
              'summary': 'Cars go about 31 mph',
              'latitude': 41.9,
              'longitude': -93.6,
              'km_ahead': 31,
              'added_seconds': 108,
            },
            {'kind': 'something new'},
          ],
        ],
      }),
    );
    final api = HttpRoutesApi(serverWith(http), UnwantedRoads(MemoryKeptValues()));
    final routes = await api.findRoutes(_start, _destination, TravelMode.cycle, via: [_ankeny]);
    expect(http.url.toString(), 'https://maps.example/v1/routes');
    expect(jsonDecode(http.body), {
      'mode': 'cycle',
      'stops': [
        {'latitude': 41.59, 'longitude': -93.61},
        {'latitude': 41.73, 'longitude': -93.6},
        {'latitude': 42.03, 'longitude': -93.63},
      ],
    });
    expect(routes.single.duration, const Duration(seconds: 2306));
    expect(routes.single.distanceKm, closeTo(58.66, 0.01));
    expect(routes.single.stops.first.latitude, _ankeny.latitude);
    expect(routes.single.stops.last.longitude, _destination.longitude);
    expect(routes.single.roads, 'I 235 East, I 35 North');
    expect(routes.single.news.isKnown, isTrue);
    expect(routes.single.news.avoided.single.road, 'Union Rd');
    expect(routes.single.news.events, hasLength(2));
    expect(routes.single.news.events.first.kind, RoadEventKind.roadwork);
    expect(routes.single.news.events.first.kmAhead, 20.5);
    expect(routes.single.news.events.last.kind, RoadEventKind.slow);
    expect(routes.single.durationNow, const Duration(seconds: 2414));
  });

  test('knows how far before the end each stop comes', () {
    const route = TripRoute(
      duration: Duration.zero,
      distanceKm: 6,
      roads: '',
      points: [],
      json: {
        'legs': [
          {'distance': 1000},
          {'distance': 2000},
          {'distance': 3000},
        ],
      },
    );
    const stop = AddedStop(name: 'Gas', point: _ankeny, metersFromEnd: 0);
    final placed = route.placeStops([stop, stop]);
    expect([for (final stop in placed) stop.metersFromEnd], [5000, 3000]);
  });

  test('avoids roads only by car, and after a restart too', () async {
    final kept = MemoryKeptValues();
    await UnwantedRoads(kept).setAvoided(RoadKind.highways, isAvoided: true);
    final unwantedRoads = UnwantedRoads(kept);
    await unwantedRoads.load();
    final http = FakeHttp(200, '{"routes": []}');
    final api = HttpRoutesApi(serverWith(http), unwantedRoads);
    await api.findRoutes(_start, _destination, TravelMode.drive);
    expect((jsonDecode(http.body) as Map)['avoid'], ['highways']);
    await api.findRoutes(_start, _destination, TravelMode.walk);
    expect(jsonDecode(http.body), isNot(contains('avoid')));

    await unwantedRoads.setAvoided(RoadKind.highways, isAvoided: false);
    await api.findRoutes(_start, _destination, TravelMode.drive);
    expect(jsonDecode(http.body), isNot(contains('avoid')));
  });

  test('sends the roads of the driven route, and reads what happens on them', () async {
    final step = {'name': 'Union Rd', 'geometry': 'abc', 'distance': 900, 'maneuver': 'Turn left'};
    final route = TripRoute(
      duration: Duration.zero,
      distanceKm: 5,
      roads: '',
      points: const [_start, _destination],
      json: {
        'legs': [
          {
            'steps': [step],
          },
          {
            'steps': [step],
          },
        ],
      },
    );
    final event = {
      'id': 'IA-1',
      'kind': 'closed',
      'road': 'Union Rd',
      'summary': 'Closed',
      'latitude': 41.7,
      'longitude': -93.6,
      'km_ahead': 2,
    };
    final http = FakeHttp(
      200,
      jsonEncode({
        'knows_events': true,
        'events': [event],
      }),
    );
    final news = await HttpRoutesApi(
      serverWith(http),
      UnwantedRoads(MemoryKeptValues()),
    ).findNews(route, TravelMode.drive);
    expect(http.url.toString(), 'https://maps.example/v1/routes/events');
    final sent = {'name': 'Union Rd', 'ref': '', 'geometry': 'abc', 'distance': 900, 'duration': 0};
    expect(jsonDecode(http.body), {
      'mode': 'drive',
      'steps': [sent, sent],
    });
    expect(news.isKnown, isTrue);
    expect(news.events.single.id, 'IA-1');
  });

  test("no way there has the server's words", () async {
    final api = HttpRoutesApi(
      serverWith(FakeHttp(404, '{"error": "No way there on this map."}')),
      UnwantedRoads(MemoryKeptValues()),
    );
    await expectLater(
      api.findRoutes(_start, _destination, TravelMode.drive),
      throwsA(isA<ServerRefused>()),
    );
  });
}
