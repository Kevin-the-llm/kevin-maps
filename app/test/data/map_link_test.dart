import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/map_link.dart';
import 'package:kevinmaps/data/routes_api.dart';

void main() {
  test('reads an address', () {
    final place = readMapLink('geo:0,0?q=1%20Main%20St%2C%20Ames')!;
    expect(place.words, '1 Main St, Ames');
    expect((place.point, place.isTrip), (null, false));

    final trip = readMapLink('google.navigation:q=Caf%C3%A9+Oak&mode=b')!;
    expect(trip.words, 'Café Oak');
    expect((trip.isTrip, trip.mode), (true, TravelMode.cycle));
  });

  test('reads a position, and its name', () {
    final plain = readMapLink('geo:42.03,-93.63;u=35?z=15')!;
    expect((plain.point!.latitude, plain.point!.longitude, plain.words), (42.03, -93.63, ''));
    final named = readMapLink('geo:0,0?q=42.03,-93.63(Oak%20Library)')!;
    expect((named.point!.latitude, named.words), (42.03, 'Oak Library'));
    expect(readMapLink('google.navigation:q=42.03,-93.63')!.point, isNotNull);
  });

  test('knows no other link', () {
    const links = [
      '',
      'geo:',
      'geo:?q=',
      'geo:95,0',
      'geo:0,0?q=%',
      'https://example.com/?q=a',
      'q=a',
    ];
    for (final link in links) {
      expect(readMapLink(link), isNull, reason: link);
    }
  });
}
