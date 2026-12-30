import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/kevin_api.dart';
import 'package:kevinmaps/data/maps_server.dart';
import 'package:kevinmaps/data/models.dart';

import 'fake_server.dart';

/// An answer as the server writes it, with one event.
String _answerWith(String start) {
  final place = {
    'kind': 'address',
    'name': '7 Oak Street',
    'category_name': '',
    'address': '7 Oak Street',
    'city': 'Ames',
    'state': 'IA',
    'postcode': '50010',
    'phone': '',
    'website': '',
    'latitude': 42.03,
    'longitude': -93.63,
    'distance_km': 2,
  };
  return jsonEncode({
    'events': [
      {'title': 'Dentist', 'start': start, 'place': place},
    ],
  });
}

const _library = FoundPlace(
  name: 'Ames Library',
  categoryName: 'Library',
  address: '1 Oak Street',
  city: 'Ames',
  state: 'IA',
  point: GeoPoint(42.03, -93.63),
  distanceKm: 0,
);

void main() {
  test('looks up hours, and says which website has them', () async {
    final week = List.filled(7, [
      [540, 1260],
    ]);
    final http = FakeHttp(200, jsonEncode({'hours': week, 'url': 'https://library.example/a?b'}));
    final found = await HttpKevinApi(serverWith(http)).findHours(_library);
    expect(jsonDecode(http.body), {'name': 'Ames Library', 'latitude': 42.03, 'longitude': -93.63});
    expect(found!.website, 'library.example');
    expect(found.hours.week.first, [(540, 1260)]);
  });

  test('no hours on the web are no error', () async {
    final http = FakeHttp(200, '{"hours": null, "url": ""}');
    expect(await HttpKevinApi(serverWith(http)).findHours(_library), isNull);
  });

  test('finds an event, and sends its words in the body', () async {
    final http = FakeHttp(200, _answerWith('2027-01-02T21:00:00Z'));
    final events = await HttpKevinApi(serverWith(http))
        .findEvents('dentist', const GeoPoint(41.5, -93.5));
    expect(http.url.path, '/v1/calendar/places');
    expect(jsonDecode(http.body), {'words': 'dentist', 'latitude': 41.5, 'longitude': -93.5});
    expect(events.single.place.name, 'Dentist');
  });

  test('a time that nobody can read is a refusal, and no crash', () async {
    final api = HttpKevinApi(serverWith(FakeHttp(200, _answerWith('next Friday'))));
    final search = api.findEvents('dentist', downtownDesMoines);
    await expectLater(search, throwsA(isA<ServerRefused>()));
  });
}
