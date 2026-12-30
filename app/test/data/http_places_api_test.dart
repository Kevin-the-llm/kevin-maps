import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/http_places_api.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/my_places.dart';
import 'package:kevinmaps/data/places_api.dart';

import 'fake_server.dart';

/// The lists as the server writes them. server/tests/test_api.py checks its side.
const _lists = '''
{"recent": [], "saved": [
  {"id": "a1", "label": "", "kind": "address", "name": "77 Prairie Lane", "category_name": "",
   "address": "77 Prairie Lane", "city": "Ames", "state": "IA", "postcode": "", "phone": "",
   "website": "", "latitude": 42.03, "longitude": -93.63},
  {"id": "b2", "label": "home", "kind": "place", "name": "Our house", "category_name": "",
   "address": "14 Grand Avenue", "city": "Ames", "state": "IA", "postcode": "", "phone": "",
   "website": "", "latitude": 42.04, "longitude": -93.64}]}
''';

const _address = FoundPlace(
  name: '77 Prairie Lane',
  categoryName: '',
  address: '77 Prairie Lane',
  city: 'Ames',
  state: 'IA',
  point: GeoPoint(42.03, -93.63),
  distanceKm: 3,
  isAddress: true,
);

void main() {
  test('saves a place under the own name, and lists home first', () async {
    final http = FakeHttp(200, _lists);
    final myPlaces = MyPlaces(HttpPlacesApi(serverWith(http)));
    addTearDown(myPlaces.dispose);
    expect(await myPlaces.save(_address.named('Grandma'), PlaceLabel.other), isNull);
    expect(http.url.path, '/v1/places/saved');
    final sent = jsonDecode(http.body) as Map<String, Object?>;
    expect((sent['name'], sent['label'], sent['kind']), ('Grandma', '', 'place'));
    expect(sent['latitude'], 42.03);
    expect([for (final saved in myPlaces.saved) saved.title], ['Home', '77 Prairie Lane']);
  });

  test('says why it could not save, and keeps the old lists', () async {
    final http = FakeHttp(409, '{"error": "You have too many saved places."}');
    final myPlaces = MyPlaces(HttpPlacesApi(serverWith(http)));
    addTearDown(myPlaces.dispose);
    final problem = await myPlaces.save(_address, PlaceLabel.home);
    expect(problem, 'You have too many saved places.');
    expect(myPlaces.saved, isEmpty);
  });
}
