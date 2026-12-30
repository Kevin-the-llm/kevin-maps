import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/trip_map.dart';

const _server = 'https://maps.example.com';

void main() {
  test('the saved tiles have the same address as the ones on the map', () {
    final savedStyle = jsonDecode(tripMapStyle(_server)) as Map<String, Object?>;
    final savedMap = (savedStyle['sources'] as Map<String, Object?>)['map'] as Map<String, Object?>;
    for (final name in ['light', 'dark']) {
      final text = File('assets/map/$name.json').readAsStringSync();
      final style = jsonDecode(text.replaceAll('{server}', _server)) as Map<String, Object?>;
      final map = (style['sources'] as Map<String, Object?>)['map'] as Map<String, Object?>;
      expect(savedMap['tiles'], map['tiles']);
      expect(savedMap['maxzoom'], map['maxzoom']);
    }
  });

  test('draws each route and a copy on each side of it', () {
    const route = [GeoPoint(41.6, -93.6), GeoPoint(41.7, -93.5)];
    final shape =
        jsonDecode(linesAroundRoutes([route, route.reversed.toList()])) as Map<String, Object?>;
    final lines = shape['coordinates'] as List<Object?>;
    expect(shape['type'], 'MultiLineString');
    expect(lines, hasLength(10));
    expect(lines.first, [
      [-93.6, 41.6],
      [-93.5, 41.7],
    ]);
  });
}
