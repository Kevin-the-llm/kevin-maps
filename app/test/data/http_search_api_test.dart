import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/http_search_api.dart';
import 'package:kevinmaps/data/maps_server.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/routes_api.dart';

import 'fake_server.dart';

HttpSearchApi _apiWith(FakeHttp http) => HttpSearchApi(serverWith(http));

/// An answer as the server writes it. server/tests/test_api.py checks its side.
const _oneAddress = '''
{"results": [{"kind": "address", "name": "12 56th Street", "category_name": "",
  "address": "12 56th Street", "city": "Ames", "state": "IA", "postcode": "50010",
  "phone": "", "website": "", "latitude": 42.03, "longitude": -93.63, "distance_km": 2}]}
''';

void main() {
  test('sends the search in the body, not in the address', () async {
    final http = FakeHttp(200, _oneAddress);
    final results = await _apiWith(http).search('12 56th', downtownDesMoines);
    expect(http.url.toString(), 'https://maps.example/v1/search');
    expect(jsonDecode(http.body), {'text': '12 56th', 'latitude': 41.5868, 'longitude': -93.625});
    expect(results.single.name, '12 56th Street');
    expect(results.single.isAddress, isTrue);
    expect(results.single.distanceKm, 2);
  });

  test('sends the route, and reads the added time', () async {
    final answer = _oneAddress.replaceFirst(
      '"distance_km": 2',
      '"distance_km": 2, "added_seconds": 90',
    );
    final http = FakeHttp(200, answer);
    const route = [downtownDesMoines, GeoPoint(42.03, -93.63)];
    final places = await _apiWith(http).searchAlong('gas', route, TravelMode.drive);
    expect(http.url.path, '/v1/search/along');
    expect(jsonDecode(http.body), {
      'text': 'gas',
      'mode': 'drive',
      'route': [
        {'latitude': 41.5868, 'longitude': -93.625},
        {'latitude': 42.03, 'longitude': -93.63},
      ],
    });
    expect(places.single.addedTime, const Duration(seconds: 90));
  });

  test('asks what is at a spot, and can hear that nothing is', () async {
    final http = FakeHttp(200, '{"place": null}');
    final place = await _apiWith(http).placeAt(downtownDesMoines, 'Library');
    expect(http.url.path, '/v1/places/at');
    expect(jsonDecode(http.body), {'name': 'Library', 'latitude': 41.5868, 'longitude': -93.625});
    expect(place, isNull);
  });

  test("a refusal has the server's words", () async {
    final http = FakeHttp(503, '{"error": "The map isn\'t ready yet."}');
    final refusal = isA<ServerRefused>().having(
      (refused) => refused.message,
      'message',
      "The map isn't ready yet.",
    );
    await expectLater(_apiWith(http).search('coffee', downtownDesMoines), throwsA(refusal));
  });

  test('an error of another shape still refuses', () async {
    final http = FakeHttp(502, '{"error": {"code": 502}}');
    final search = _apiWith(http).search('coffee', downtownDesMoines);
    await expectLater(search, throwsA(isA<ServerRefused>()));
  });

  test('a page from something else means the server is out of reach', () async {
    final search = _apiWith(FakeHttp(200, '<html>')).search('coffee', downtownDesMoines);
    await expectLater(search, throwsA(isA<NotHome>()));
  });

  test('an answer without results asks for an update', () async {
    final search = _apiWith(FakeHttp(200, '{}')).search('coffee', downtownDesMoines);
    await expectLater(search, throwsA(isA<ServerRefused>()));
  });
}
