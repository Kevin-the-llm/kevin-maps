import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/map_style.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final isDark in [false, true]) {
    test('everything on the map comes from home, dark: $isDark', () async {
      final style = await loadMapStyle(isDark: isDark, serverAddress: 'https://maps.example');
      final addresses = RegExp(r'https?://[^/"\\]+').allMatches(style).map((match) => match[0]);
      // The others are links in the credit, which only a tap opens.
      expect(addresses.toSet(), {
        'https://maps.example',
        'https://www.openstreetmap.org',
        'https://protomaps.com',
        'https://docs.overturemaps.org',
      });
      expect(style, isNot(contains('{server}')));
    });
  }

  test('the photos hide the ground, and the names stay on top', () async {
    final style = await loadMapStyle(
      isDark: false,
      serverAddress: 'https://maps.example',
      satelliteYear: 2023,
    );
    final parts = jsonDecode(style) as Map<String, Object?>;
    final layers = (parts['layers'] as List<Object?>).cast<Map<String, Object?>>();
    final ids = [for (final layer in layers) layer['id'] as String];
    expect(ids.toSet(), hasLength(ids.length));
    expect(ids.indexOf('photos'), greaterThan(ids.indexOf('buildings')));
    expect(ids.indexOf('photos'), lessThan(ids.indexOf('roads_minor')));
    expect(ids.last, 'places_country');
    expect(style, contains('https://maps.example/v1/map/satellite/{z}/{x}/{y}'));
    expect(style, contains('USGS, 2023'));
  });

  test('the demo map needs no server', () async {
    final style = await loadMapStyle(isDark: false, serverAddress: null);
    final parts = jsonDecode(style) as Map<String, Object?>;
    expect(parts['sources'], isEmpty);
    expect(parts['layers'], hasLength(1));
    expect(parts, isNot(contains('glyphs')));
  });
}
