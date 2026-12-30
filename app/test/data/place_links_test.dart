import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/place_links.dart';

FoundPlace _place({String phone = '', String website = '', String address = '512 Elm Street'}) {
  return FoundPlace(
    name: 'Cedar Creek Coffee',
    categoryName: 'Coffee shop',
    address: address,
    city: '',
    state: '',
    point: const GeoPoint(41.5905, -93.611),
    distanceKm: 1,
    phone: phone,
    website: website,
  );
}

void main() {
  test('a number opens the dialer', () {
    expect(phoneLink(_place(phone: '+15155550123')).toString(), 'tel:+15155550123');
    expect(phoneLink(_place()), isNull);
  });

  test('only a web address opens as a website', () {
    expect(websiteLink(_place(website: 'HTTP://example.com/a')).toString(), 'http://example.com/a');
    for (final other in [
      '',
      'example.com',
      'intent://example.com',
      'javascript:alert(1)',
      'https://',
    ]) {
      expect(websiteLink(_place(website: other)), isNull, reason: other);
    }
  });

  test('sharing sends the name, the address and a link that works for everyone', () {
    expect(
      shareText(_place()),
      'Cedar Creek Coffee\n'
      '512 Elm Street\n'
      'https://www.openstreetmap.org/?mlat=41.59050&mlon=-93.61100#map=17/41.59050/-93.61100',
    );
    expect(shareText(_place(address: '')).split('\n'), hasLength(2));
  });
}
